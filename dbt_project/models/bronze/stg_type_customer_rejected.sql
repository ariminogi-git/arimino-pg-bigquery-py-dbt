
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

),

rejected_type_customer AS (

    -- Lignes avec des colonnes NULL ou vides
    SELECT
        CD_TYPE_CUSTOMER,
        LIB_TYPE_CUSTOMER,
        CAST(NULL AS INT64) AS RN,

        ARRAY_TO_STRING(
            ARRAY(
                SELECT reason
                FROM UNNEST([
                    IF(CD_TYPE_CUSTOMER IS NULL, 'CD_TYPE_CUSTOMER', NULL),
                    IF(LIB_TYPE_CUSTOMER IS NULL, 'LIB_TYPE_CUSTOMER', NULL)
                ]) AS reason
                WHERE reason IS NOT NULL
            ),
            ', '
        ) AS REJECTION_REASON

    FROM cleaned_type_customer

    WHERE CD_TYPE_CUSTOMER IS NULL
       OR LIB_TYPE_CUSTOMER IS NULL

    UNION ALL

    -- Doublons sur CD_TYPE_CUSTOMER
    SELECT
        CD_TYPE_CUSTOMER,
        LIB_TYPE_CUSTOMER,
        RN,
        'deduplicate key' AS REJECTION_REASON

    FROM ranked_type_customer

    WHERE RN > 1

)

SELECT *
FROM rejected_type_customer
