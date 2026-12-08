
{{
    config(
        materialized = 'view',
        schema = 'silver'
    )
}}

WITH cleaned_type_customer AS (

    SELECT
        NULLIF(TRIM(CD_TYPE_CUSTOMER), '') AS CD_TYPE_CUSTOMER,

        NULLIF(
            TRIM(
                REGEXP_REPLACE(
                    INITCAP(LIB_TYPE_CUSTOMER),
                    r'\s+',
                    ' '
                )
            ),
            ''
        ) AS LIB_TYPE_CUSTOMER

    FROM {{ source('bronze', 'TYPE_CUSTOMER') }}

),

valid_type_customer AS (

    SELECT *
    FROM cleaned_type_customer
    WHERE CD_TYPE_CUSTOMER IS NOT NULL
      AND LIB_TYPE_CUSTOMER IS NOT NULL

),

ranked_type_customer AS (

    SELECT
        *,
        ROW_NUMBER() OVER (
            PARTITION BY CD_TYPE_CUSTOMER
            ORDER BY LIB_TYPE_CUSTOMER
        ) AS RN

    FROM valid_type_customer

)

SELECT
    CD_TYPE_CUSTOMER,
    LIB_TYPE_CUSTOMER

FROM ranked_type_customer
WHERE RN = 1
