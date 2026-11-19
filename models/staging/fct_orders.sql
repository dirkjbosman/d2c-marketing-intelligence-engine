-- Fact: Orders (alias of staging with derived fields)
-- Used as the single source of truth for order economics across all marts.
SELECT
    *,
    CAST(created_at AS DATE) AS order_date
FROM {{ ref('stg_shopify__orders') }}
WHERE financial_status IN ('paid', 'partially_paid', 'refunded')
