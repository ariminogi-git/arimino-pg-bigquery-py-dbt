
{{
    config(
        materialized = 'view',
        schema = 'silver'
    )
}}

WITH cleaned_category AS (

    SELECT
        NULLIF(TRIM(CD_CATEGORY), '') AS CD_CATEGORY,

        NULLIF(
            TRIM(
                REGEXP_REPLACE(
                    INITCAP(LIB_CATEGORY),
                    r'\s+',
                    ' '
                )
            ),
            ''
        ) AS LIB_CATEGORY

    FROM {{ source('bronze', 'CATEGORY') }}

),

valid_category AS (

    SELECT *
    FROM cleaned_category
    WHERE CD_CATEGORY IS NOT NULL
      AND LIB_CATEGORY IS NOT NULL

),

ranked_category AS (

    SELECT
        *,
        ROW_NUMBER() OVER (
            PARTITION BY CD_CATEGORY
            ORDER BY LIB_CATEGORY
        ) AS RN

    FROM valid_category

),

rejected_category AS (

    SELECT
        CD_CATEGORY,
        LIB_CATEGORY,
        CAST(NULL AS INT64) AS RN,

        ARRAY_TO_STRING(
            ARRAY(
                SELECT reason
                FROM UNNEST([
                    IF(CD_CATEGORY IS NULL, 'CD_CATEGORY', NULL),
                    IF(LIB_CATEGORY IS NULL, 'LIB_CATEGORY', NULL)
                ]) AS reason
                WHERE reason IS NOT NULL
            ),
            ', '
        ) AS REJECTION_REASON

    FROM cleaned_category

    WHERE CD_CATEGORY IS NULL
       OR LIB_CATEGORY IS NULL

    UNION ALL

    SELECT
        CD_CATEGORY,
        LIB_CATEGORY,
        RN,
        'deduplicate key' AS REJECTION_REASON

    FROM ranked_category

    WHERE RN > 1

)

SELECT *
FROM rejected_category
