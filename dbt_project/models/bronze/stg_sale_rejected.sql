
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
        ) AS SALE_ID_COUNT,

        ROW_NUMBER() OVER (
            PARTITION BY SALE_ID
            ORDER BY DT_SALE_RAW, CUSTOMER_ID
        ) AS RN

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

),

invalid_sale AS (

    SELECT
        SALE_ID,
        DT_SALE_RAW,
        DT_SALE,
        CUSTOMER_ID,

        CASE
            WHEN SALE_ID_COUNT > 1 THEN RN
            ELSE CAST(NULL AS INT64)
        END AS RN,

        ARRAY_TO_STRING(
            ARRAY(
                SELECT reason
                FROM UNNEST([
                    IF(SALE_ID IS NULL, 'SALE_ID manquant', NULL),

                    IF(DT_SALE_RAW IS NULL,
                       'DT_SALE manquante', NULL),

                    IF(DT_SALE_RAW IS NOT NULL AND DT_SALE IS NULL,
                       'DT_SALE invalide', NULL),

                    IF(CUSTOMER_ID IS NULL,
                       'CUSTOMER_ID manquant', NULL),

                    IF(
                        CUSTOMER_ID IS NOT NULL AND NOT CUSTOMER_EXISTS,
                        'CUSTOMER_ID inexistant',
                        NULL
                    ),

                    IF(SALE_ID_COUNT > 1,
                       'SALE_ID dupliqué', NULL)
                ]) AS reason
                WHERE reason IS NOT NULL
            ),
            ', '
        ) AS REJECTION_REASON

    FROM validated_sale

    WHERE SALE_ID IS NULL
       OR DT_SALE IS NULL
       OR CUSTOMER_ID IS NULL
       OR NOT CUSTOMER_EXISTS
       OR SALE_ID_COUNT > 1

)

SELECT *
FROM invalid_sale
