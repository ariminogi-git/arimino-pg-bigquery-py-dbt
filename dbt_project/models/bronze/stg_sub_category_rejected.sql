
{{
    config(
        materialized = 'view',
        schema = 'silver'
    )
}}

WITH cleaned_sub_category AS (

    SELECT
        NULLIF(TRIM(CD_SUBCATEGORY), '') AS CD_SUBCATEGORY,

        NULLIF(
            TRIM(
                REGEXP_REPLACE(
                    INITCAP(LIB_SUBCATEGORY),
                    r'\s+',
                    ' '
                )
            ),
            ''
        ) AS LIB_SUBCATEGORY,

        NULLIF(TRIM(CD_CATEGORY), '') AS CD_CATEGORY

    FROM {{ source('bronze', 'SUB_CATEGORY') }}

),

validated_sub_category AS (

    SELECT
        s.*,
        EXISTS (
            SELECT 1
            FROM {{ ref('stg_category_deduplicated') }} c
            WHERE c.CD_CATEGORY = s.CD_CATEGORY
        ) AS CATEGORY_EXISTS

    FROM cleaned_sub_category s

),

valid_sub_category AS (

    SELECT *
    FROM validated_sub_category
    WHERE CD_SUBCATEGORY IS NOT NULL
      AND LIB_SUBCATEGORY IS NOT NULL
      AND CD_CATEGORY IS NOT NULL
      AND CATEGORY_EXISTS = TRUE

),

ranked_sub_category AS (

    SELECT
        *,
        ROW_NUMBER() OVER (
            PARTITION BY CD_SUBCATEGORY
            ORDER BY CD_CATEGORY, LIB_SUBCATEGORY
        ) AS RN

    FROM valid_sub_category

),

rejected_sub_category AS (

    -- Champs obligatoires manquants ou catégorie inexistante
    SELECT
        CD_SUBCATEGORY,
        LIB_SUBCATEGORY,
        CD_CATEGORY,
        CAST(NULL AS INT64) AS RN,

        ARRAY_TO_STRING(
            ARRAY(
                SELECT reason
                FROM UNNEST([
                    IF(CD_SUBCATEGORY IS NULL, 'CD_SUBCATEGORY', NULL),
                    IF(LIB_SUBCATEGORY IS NULL, 'LIB_SUBCATEGORY', NULL),
                    IF(CD_CATEGORY IS NULL, 'CD_CATEGORY', NULL),
                    IF(
                        CD_CATEGORY IS NOT NULL AND NOT CATEGORY_EXISTS,
                        'CD_CATEGORY does not exist',
                        NULL
                    )
                ]) AS reason
                WHERE reason IS NOT NULL
            ),
            ', '
        ) AS REJECTION_REASON

    FROM validated_sub_category

    WHERE CD_SUBCATEGORY IS NULL
       OR LIB_SUBCATEGORY IS NULL
       OR CD_CATEGORY IS NULL
       OR NOT CATEGORY_EXISTS

    UNION ALL

    -- Doublons sur CD_SUBCATEGORY
    SELECT
        CD_SUBCATEGORY,
        LIB_SUBCATEGORY,
        CD_CATEGORY,
        RN,
        'Duplicate CD_SUBCATEGORY - deterministic selection'
            AS REJECTION_REASON

    FROM ranked_sub_category

    WHERE RN > 1

)

SELECT *
FROM rejected_sub_category
