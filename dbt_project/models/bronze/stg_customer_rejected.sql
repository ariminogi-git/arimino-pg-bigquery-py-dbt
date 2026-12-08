
{{
    config(
        materialized = 'view',
        schema = 'silver'
    )
}}

WITH cleaned_customer AS (

    SELECT
        NULLIF(TRIM(CUSTOMER_ID), '') AS CUSTOMER_ID,

        NULLIF(
            TRIM(REGEXP_REPLACE(INITCAP(LAST_NAME), r'\s+', ' ')),
            ''
        ) AS LAST_NAME,

        NULLIF(
            TRIM(REGEXP_REPLACE(INITCAP(FIRST_NAME), r'\s+', ' ')),
            ''
        ) AS FIRST_NAME,

        NULLIF(
            TRIM(REGEXP_REPLACE(ADDRESS, r'\s+', ' ')),
            ''
        ) AS ADDRESS,

        NULLIF(TRIM(POSTAL_CODE), '') AS POSTAL_CODE,

        NULLIF(
            TRIM(REGEXP_REPLACE(INITCAP(CITY), r'\s+', ' ')),
            ''
        ) AS CITY,

        NULLIF(
            TRIM(REGEXP_REPLACE(INITCAP(COUNTRY), r'\s+', ' ')),
            ''
        ) AS COUNTRY,

        NULLIF(TRIM(CD_TYPE_CUSTOMER), '') AS CD_TYPE_CUSTOMER

    FROM {{ source('bronze', 'CUSTOMER') }}

),

validated_customer AS (

    SELECT
        *,
        EXISTS (
            SELECT 1
            FROM {{ ref('stg_type_customer_deduplicated') }} AS customer_type
            WHERE customer_type.CD_TYPE_CUSTOMER =
                  cleaned_customer.CD_TYPE_CUSTOMER
        ) AS TYPE_EXISTS

    FROM cleaned_customer

),

valid_customer AS (

    SELECT *
    FROM validated_customer

    WHERE CUSTOMER_ID IS NOT NULL
      AND LAST_NAME IS NOT NULL
      AND FIRST_NAME IS NOT NULL
      AND ADDRESS IS NOT NULL
      AND POSTAL_CODE IS NOT NULL
      AND CITY IS NOT NULL
      AND COUNTRY IS NOT NULL
      AND CD_TYPE_CUSTOMER IS NOT NULL
      AND TYPE_EXISTS

),

ranked_customer AS (

    SELECT
        *,
        ROW_NUMBER() OVER (
            PARTITION BY CUSTOMER_ID
            ORDER BY
                LAST_NAME,
                FIRST_NAME,
                ADDRESS,
                POSTAL_CODE,
                CITY,
                COUNTRY,
                CD_TYPE_CUSTOMER
        ) AS RN

    FROM valid_customer

),

rejected_customer AS (

    -- Champs obligatoires manquants ou type client inexistant

    SELECT
        CUSTOMER_ID,
        LAST_NAME,
        FIRST_NAME,
        ADDRESS,
        POSTAL_CODE,
        CITY,
        COUNTRY,
        CD_TYPE_CUSTOMER,

        CAST(NULL AS INT64) AS RN,

        ARRAY_TO_STRING(
            ARRAY(
                SELECT reason
                FROM UNNEST([

                    IF(CUSTOMER_ID IS NULL, 'CUSTOMER_ID missing', NULL),
                    IF(LAST_NAME IS NULL, 'LAST_NAME missing', NULL),
                    IF(FIRST_NAME IS NULL, 'FIRST_NAME missing', NULL),
                    IF(ADDRESS IS NULL, 'ADDRESS missing', NULL),
                    IF(POSTAL_CODE IS NULL, 'POSTAL_CODE missing', NULL),
                    IF(CITY IS NULL, 'CITY missing', NULL),
                    IF(COUNTRY IS NULL, 'COUNTRY missing', NULL),
                    IF(CD_TYPE_CUSTOMER IS NULL, 'CD_TYPE_CUSTOMER missing', NULL),

                    IF(
                        CD_TYPE_CUSTOMER IS NOT NULL
                        AND NOT TYPE_EXISTS,
                        'CD_TYPE_CUSTOMER does not exist',
                        NULL
                    )

                ]) AS reason
                WHERE reason IS NOT NULL
            ),
            ', '
        ) AS REJECTION_REASON

    FROM validated_customer

    WHERE CUSTOMER_ID IS NULL
       OR LAST_NAME IS NULL
       OR FIRST_NAME IS NULL
       OR ADDRESS IS NULL
       OR POSTAL_CODE IS NULL
       OR CITY IS NULL
       OR COUNTRY IS NULL
       OR CD_TYPE_CUSTOMER IS NULL
       OR NOT TYPE_EXISTS

    UNION ALL

    -- Doublons sur CUSTOMER_ID

    SELECT
        CUSTOMER_ID,
        LAST_NAME,
        FIRST_NAME,
        ADDRESS,
        POSTAL_CODE,
        CITY,
        COUNTRY,
        CD_TYPE_CUSTOMER,
        RN,
        'Duplicate CUSTOMER_ID - deterministic selection' AS REJECTION_REASON

    FROM ranked_customer

    WHERE RN > 1

)

SELECT *
FROM rejected_customer
