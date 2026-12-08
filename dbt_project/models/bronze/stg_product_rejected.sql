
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

),

rejected_product AS (

    -- Lignes invalides selon les règles métier

    SELECT
        CD_PRODUCT,
        LIB_PRODUCT,
        PRICE_PRODUCT_RAW AS PRICE_PRODUCT,
        CD_SUBCATEGORY,
        CAST(NULL AS INT64) AS RN,

        ARRAY_TO_STRING(
            ARRAY(
                SELECT reason
                FROM UNNEST([

                    IF(
                        CD_PRODUCT IS NULL,
                        'CD_PRODUCT missing',
                        NULL
                    ),

                    IF(
                        LIB_PRODUCT IS NULL,
                        'LIB_PRODUCT missing',
                        NULL
                    ),

                    IF(
                        PRICE_PRODUCT_RAW IS NULL,
                        'PRICE_PRODUCT missing',
                        NULL
                    ),

                    IF(
                        PRICE_PRODUCT_RAW IS NOT NULL
                        AND PRICE_PRODUCT IS NULL,
                        'PRICE_PRODUCT not numeric (point decimal required)',
                        NULL
                    ),

                    IF(
                        PRICE_PRODUCT IS NOT NULL
                        AND PRICE_PRODUCT <= 0,
                        'PRICE_PRODUCT must be greater than zero',
                        NULL
                    ),

                    IF(
                        CD_SUBCATEGORY IS NULL,
                        'CD_SUBCATEGORY missing',
                        NULL
                    ),

                    IF(
                        CD_SUBCATEGORY IS NOT NULL
                        AND NOT SUBCATEGORY_EXISTS,
                        'CD_SUBCATEGORY does not exist',
                        NULL
                    )

                ]) AS reason
                WHERE reason IS NOT NULL
            ),
            ', '
        ) AS REJECTION_REASON

    FROM validated_product

    WHERE CD_PRODUCT IS NULL
       OR LIB_PRODUCT IS NULL
       OR PRICE_PRODUCT_RAW IS NULL
       OR PRICE_PRODUCT IS NULL
       OR PRICE_PRODUCT <= 0
       OR CD_SUBCATEGORY IS NULL
       OR NOT SUBCATEGORY_EXISTS

    UNION ALL

    -- Doublons : conservation de RN = 1

    SELECT
        CD_PRODUCT,
        LIB_PRODUCT,
        CAST(PRICE_PRODUCT AS STRING) AS PRICE_PRODUCT,
        CD_SUBCATEGORY,
        RN,
        'Duplicate CD_PRODUCT - alphabetical selection' AS REJECTION_REASON

    FROM ranked_product

    WHERE RN > 1

)

SELECT *
FROM rejected_product
