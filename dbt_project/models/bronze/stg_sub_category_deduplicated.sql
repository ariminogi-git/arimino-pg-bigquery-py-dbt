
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

)

SELECT
    CD_SUBCATEGORY,
    LIB_SUBCATEGORY,
    CD_CATEGORY

FROM ranked_sub_category
WHERE RN = 1
