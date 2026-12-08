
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

)

SELECT
    CD_CATEGORY,
    LIB_CATEGORY

FROM ranked_category
WHERE RN = 1
