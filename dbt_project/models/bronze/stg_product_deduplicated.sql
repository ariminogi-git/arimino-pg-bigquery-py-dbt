
{{
    config(
        materialized = 'view',
        schema = 'silver'
    )
}}

WITH cleaned_product AS (

    SELECT
        NULLIF(TRIM(CD_PRODUCT), '') AS CD_PRODUCT,

        NULLIF(
            TRIM(
                REGEXP_REPLACE(
                    INITCAP(LIB_PRODUCT),
                    r'\s+',
                    ' '
                )
            ),
            ''
        ) AS LIB_PRODUCT,

        NULLIF(TRIM(PRICE_PRODUCT), '') AS PRICE_PRODUCT_RAW,

        SAFE_CAST(
            NULLIF(TRIM(PRICE_PRODUCT), '') AS NUMERIC
        ) AS PRICE_PRODUCT,

        NULLIF(TRIM(CD_SUBCATEGORY), '') AS CD_SUBCATEGORY

    FROM {{ source('bronze', 'PRODUCT') }}

),

validated_product AS (

    SELECT
        *,
        EXISTS (
            SELECT 1
            FROM {{ ref('stg_sub_category_deduplicated') }} AS subcategory
            WHERE subcategory.CD_SUBCATEGORY = cleaned_product.CD_SUBCATEGORY
        ) AS SUBCATEGORY_EXISTS

    FROM cleaned_product

),

valid_product AS (

    SELECT
        CD_PRODUCT,
        LIB_PRODUCT,
        PRICE_PRODUCT,
        CD_SUBCATEGORY

    FROM validated_product

    WHERE CD_PRODUCT IS NOT NULL
      AND LIB_PRODUCT IS NOT NULL
      AND PRICE_PRODUCT IS NOT NULL
      AND PRICE_PRODUCT > 0
      AND CD_SUBCATEGORY IS NOT NULL
      AND SUBCATEGORY_EXISTS

),

ranked_product AS (

    SELECT
        *,
        ROW_NUMBER() OVER (
            PARTITION BY CD_PRODUCT
            ORDER BY
                LIB_PRODUCT ASC,
                PRICE_PRODUCT ASC,
                CD_SUBCATEGORY ASC
        ) AS RN

    FROM valid_product

)

SELECT
    CD_PRODUCT,
    LIB_PRODUCT,
    PRICE_PRODUCT,
    CD_SUBCATEGORY,
    RN

FROM ranked_product

WHERE RN = 1
