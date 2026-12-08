
{{
    config(
        materialized = 'view',
        schema = 'silver'
    )
}}

WITH cleaned_detail_sale AS (

    SELECT
        NULLIF(TRIM(SALE_ID), '') AS SALE_ID,
        NULLIF(TRIM(CD_PRODUCT), '') AS CD_PRODUCT,
        NULLIF(TRIM(QUANTITY_SOLD), '') AS QUANTITY_SOLD_RAW,
        NULLIF(TRIM(SALE_PRICE), '') AS SALE_PRICE_RAW

    FROM {{ source('bronze', 'DETAIL_SALE') }}

),

normalized_detail_sale AS (

    SELECT
        SALE_ID,
        CD_PRODUCT,

        SAFE_CAST(QUANTITY_SOLD_RAW AS INT64) AS QUANTITY_SOLD,

        SAFE_CAST(
            REPLACE(SALE_PRICE_RAW, ',', '.')
            AS NUMERIC
        ) AS SALE_PRICE

    FROM cleaned_detail_sale

),

counted_detail_sale AS (

    SELECT
        *,

        COUNTIF(
            SALE_ID IS NOT NULL
            AND CD_PRODUCT IS NOT NULL
        ) OVER (
            PARTITION BY SALE_ID, CD_PRODUCT
        ) AS DETAIL_KEY_COUNT

    FROM normalized_detail_sale

),

validated_detail_sale AS (

    SELECT
        d.*,

        EXISTS (
            SELECT 1
            FROM {{ ref('stg_sale_deduplicated') }} s
            WHERE s.SALE_ID = d.SALE_ID
        ) AS SALE_EXISTS,

        EXISTS (
            SELECT 1
            FROM {{ ref('stg_product_deduplicated') }} p
            WHERE p.CD_PRODUCT = d.CD_PRODUCT
        ) AS PRODUCT_EXISTS

    FROM counted_detail_sale d

)

SELECT
    SALE_ID,
    CD_PRODUCT,
    QUANTITY_SOLD,
    SALE_PRICE

FROM validated_detail_sale

WHERE SALE_ID IS NOT NULL
  AND CD_PRODUCT IS NOT NULL
  AND QUANTITY_SOLD > 0
  AND SALE_PRICE > 0
  AND DETAIL_KEY_COUNT = 1
  AND SALE_EXISTS
  AND PRODUCT_EXISTS
