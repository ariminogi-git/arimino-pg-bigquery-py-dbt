
{{
    config(
        materialized = 'view',
        schema = 'silver'
    )
}}

WITH cleaned_sale AS (

    SELECT
        NULLIF(TRIM(SALE_ID), '') AS SALE_ID,
        NULLIF(TRIM(DT_SALE), '') AS DT_SALE_RAW,
        NULLIF(TRIM(CUSTOMER_ID), '') AS CUSTOMER_ID

    FROM {{ source('bronze', 'SALE') }}

),

normalized_sale AS (

    SELECT
        SALE_ID,
        DT_SALE_RAW,

        COALESCE(
            SAFE.PARSE_DATE('%d/%m/%Y', DT_SALE_RAW),
            SAFE.PARSE_DATE('%Y-%m-%d', DT_SALE_RAW)
        ) AS DT_SALE,

        CUSTOMER_ID

    FROM cleaned_sale

),

counted_sale AS (

    SELECT
        *,
        COUNT(*) OVER (
            PARTITION BY SALE_ID
        ) AS SALE_ID_COUNT

    FROM normalized_sale

),

validated_sale AS (

    SELECT
        s.*,

        EXISTS (
            SELECT 1
            FROM {{ ref('stg_customer_deduplicated') }} c
            WHERE c.CUSTOMER_ID = s.CUSTOMER_ID
        ) AS CUSTOMER_EXISTS

    FROM counted_sale s

)

SELECT
    SALE_ID,
    DT_SALE,
    CUSTOMER_ID

FROM validated_sale

WHERE SALE_ID IS NOT NULL
  AND DT_SALE IS NOT NULL
  AND CUSTOMER_ID IS NOT NULL
  AND CUSTOMER_EXISTS
  AND SALE_ID_COUNT = 1
