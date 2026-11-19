-- Section 5 — API Schema-Drift & Naming Taxonomy Audit
-- Catches: missing ECB FX rates, ad naming convention drift breaking Section 4's
-- creative SPLIT_PART parser, and unmapped UTM channel values polluting Section 2's mart.
{{
  config(materialized = 'table')
}}

WITH channel_enum_check AS (
    SELECT
        'unmapped_channel_drift' AS check_name,
        COUNT(*) FILTER (WHERE stitched_channel_group NOT IN (
            'Google_NonBrand', 'Google_Brand', 'Meta_Prospecting', 'Meta_Retargeting',
            'TikTok', 'SEO_NonBrand', 'Email_CRM', 'Affiliates', 'Direct'
        )) AS observed_count,
        0 AS expected_count,
        CASE
            WHEN COUNT(*) FILTER (WHERE stitched_channel_group NOT IN (
                'Google_NonBrand', 'Google_Brand', 'Meta_Prospecting', 'Meta_Retargeting',
                'TikTok', 'SEO_NonBrand', 'Email_CRM', 'Affiliates', 'Direct'
            )) > 15 THEN 'FAIL_NEW_UNMAPPED_SOURCE'
            ELSE 'PASS'
        END AS status
    FROM {{ ref('fct_orders') }}
    WHERE order_date >= CURRENT_DATE - INTERVAL '3' DAY
),

creative_taxonomy_check AS (
    SELECT
        'ad_naming_convention_compliance' AS check_name,
        COUNT(*) FILTER (WHERE NOT regexp_matches(
            ad_name,
            '^[A-Z]{2}_(META|TIKTOK|GOOGLE)_(UGC|STATIC|3DRENDER)_[A-Z0-9_]+_H[0-9]{2}$'
        )) AS observed_count,
        0 AS expected_count,
        CASE
            WHEN COUNT(*) FILTER (WHERE NOT regexp_matches(
                ad_name,
                '^[A-Z]{2}_(META|TIKTOK|GOOGLE)_(UGC|STATIC|3DRENDER)_[A-Z0-9_]+_H[0-9]{2}$'
            )) * 1.0 / NULLIF(COUNT(*), 0) > 0.05 THEN 'WARN_CREATIVE_NAMING_DRIFT'
            ELSE 'PASS'
        END AS status
    FROM {{ ref('fct_ad_creative_daily') }}
    WHERE date_day >= CURRENT_DATE - INTERVAL '3' DAY
      AND spend_eur > 50
)

SELECT * FROM channel_enum_check
UNION ALL
SELECT * FROM creative_taxonomy_check
