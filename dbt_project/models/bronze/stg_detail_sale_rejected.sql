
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
        NULLIF(TRIM(QUANTITY_SOLD), '') AS QUANTITY_SOLD,
        NULLIF(TRIM(SALE_PRICE), '') AS SALE_PRICE

    FROM {{ source('bronze', 'DETAIL_SALE') }}

),

normalized_detail_sale AS (

    SELECT
        SALE_ID,
        CD_PRODUCT,
        QUANTITY_SOLD,
        SALE_PRICE,

        SAFE_CAST(QUANTITY_SOLD AS INT64) AS QUANTITY_SOLD_NUM,

        SAFE_CAST(
            REPLACE(SALE_PRICE, ',', '.')
            AS NUMERIC
        ) AS SALE_PRICE_NUM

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
        ) AS DETAIL_KEY_COUNT,

        ROW_NUMBER() OVER (
            PARTITION BY SALE_ID, CD_PRODUCT
            ORDER BY QUANTITY_SOLD, SALE_PRICE
        ) AS RN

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
    SALE_PRICE,

    CASE
        WHEN DETAIL_KEY_COUNT > 1 THEN RN
        ELSE CAST(NULL AS INT64)
    END AS RN,

    ARRAY_TO_STRING(
        ARRAY(
            SELECT reason
            FROM UNNEST([
                IF(SALE_ID IS NULL,
                   'SALE_ID manquant', NULL),

                IF(CD_PRODUCT IS NULL,
                   'CD_PRODUCT manquant', NULL),

                IF(QUANTITY_SOLD IS NULL,
                   'QUANTITY_SOLD manquante', NULL),

                IF(
                    QUANTITY_SOLD IS NOT NULL
                    AND QUANTITY_SOLD_NUM IS NULL,
                    'QUANTITY_SOLD non numérique', NULL
                ),

                IF(QUANTITY_SOLD_NUM <= 0,
                   'QUANTITY_SOLD doit être positive', NULL),

                IF(SALE_PRICE IS NULL,
                   'SALE_PRICE manquant', NULL),

                IF(
                    SALE_PRICE IS NOT NULL
                    AND SALE_PRICE_NUM IS NULL,
                    'SALE_PRICE non numérique', NULL
                ),

                IF(SALE_PRICE_NUM <= 0,
                   'SALE_PRICE doit être positif', NULL),

                IF(
                    SALE_ID IS NOT NULL AND NOT SALE_EXISTS,
                    'SALE_ID inexistant dans SALE', NULL
                ),

                IF(
                    CD_PRODUCT IS NOT NULL AND NOT PRODUCT_EXISTS,
                    'CD_PRODUCT inexistant dans PRODUCT', NULL
                ),

                IF(
                    DETAIL_KEY_COUNT > 1,
                    'Doublon SALE_ID + CD_PRODUCT',
                    NULL
                )
            ]) AS reason
            WHERE reason IS NOT NULL
        ),
        ', '
    ) AS REJECTION_REASON

FROM validated_detail_sale

WHERE SALE_ID IS NULL
   OR CD_PRODUCT IS NULL
   OR QUANTITY_SOLD IS NULL
   OR QUANTITY_SOLD_NUM IS NULL
   OR QUANTITY_SOLD_NUM <= 0
   OR SALE_PRICE IS NULL
   OR SALE_PRICE_NUM IS NULL
   OR SALE_PRICE_NUM <= 0
   OR NOT SALE_EXISTS
   OR NOT PRODUCT_EXISTS
   OR DETAIL_KEY_COUNT > 1
