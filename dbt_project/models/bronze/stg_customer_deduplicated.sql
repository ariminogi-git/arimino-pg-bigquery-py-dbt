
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

)

SELECT
    CUSTOMER_ID,
    LAST_NAME,
    FIRST_NAME,
    ADDRESS,
    POSTAL_CODE,
    CITY,
    COUNTRY,
    CD_TYPE_CUSTOMER

FROM ranked_customer

WHERE RN = 1
