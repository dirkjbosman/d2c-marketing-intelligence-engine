-- Section 5 — Platform ROAS vs. Causal CM3 Reality Check
-- The executive table that challenges misleading vanity metrics.
-- Story: Google Brand shows 11.4x platform ROAS but 0.52x causal iPOAS (organic cannibal).
--        Meta Prospecting shows 2.1x platform ROAS but 2.45x causal iPOAS (under-credited halo).
{{
  config(materialized = 'table')
}}

WITH platform_summary AS (
    SELECT
        channel_group,
        SUM(spend_eur) AS ad_spend_eur,
        SUM(platform_reported_gross_rev_eur) AS platform_reported_gross_rev_eur
    FROM {{ ref('fct_ad_spend') }}
    WHERE date_day >= CURRENT_DATE - INTERVAL '30' DAY
    GROUP BY 1
),

realized_channel_cm2 AS (
    SELECT
        stitched_channel_group AS channel_group,
        SUM(cm2_pre_marketing_eur) AS realized_cm2_ex_vat_eur
    FROM {{ ref('mart_daily_marketing_economics') }}
    WHERE date_day >= CURRENT_DATE - INTERVAL '30' DAY
    GROUP BY 1
)

SELECT
    p.channel_group,
    ROUND(p.ad_spend_eur, 0) AS ad_spend_eur,

    -- 1. Misleading: In-Platform Reported ROAS (gross incl. VAT, 7d click/1d view, un-deduped)
    ROUND(p.platform_reported_gross_rev_eur / NULLIF(p.ad_spend_eur, 0), 2) AS misleading_platform_roas,

    -- 2. Reality A: Strip VAT, deduct COGS/freight/fees & returns → Realized POAS
    ROUND(COALESCE(f.realized_cm2_ex_vat_eur, 0) / NULLIF(p.ad_spend_eur, 0), 2) AS realized_attributed_poas,

    -- 3. Reality B: Apply Section 3 Geo-Lift calibration → True Causal iPOAS
    ROUND(COALESCE(f.realized_cm2_ex_vat_eur, 0) * COALESCE(c.geolift_calibration_multiplier, 1.0)
          / NULLIF(p.ad_spend_eur, 0), 2) AS true_causal_ipoas,

    -- 4. Governance verdict for the monthly capital allocation review
    CASE
        WHEN p.platform_reported_gross_rev_eur / NULLIF(p.ad_spend_eur, 0) >= 5.0
             AND COALESCE(f.realized_cm2_ex_vat_eur, 0) * COALESCE(c.geolift_calibration_multiplier, 1.0)
                 / NULLIF(p.ad_spend_eur, 0) < 1.0
            THEN 'CHALLENGE & CUT: High vanity ROAS masks organic/SEO cannibalization (causal iPOAS < 1.0x)'
        WHEN p.platform_reported_gross_rev_eur / NULLIF(p.ad_spend_eur, 0) < 3.0
             AND COALESCE(f.realized_cm2_ex_vat_eur, 0) * COALESCE(c.geolift_calibration_multiplier, 1.0)
                 / NULLIF(p.ad_spend_eur, 0) >= 1.8
            THEN 'DEFEND & SCALE: Platform under-credits 45d consideration halo; Geo-Lift proves high iPOAS'
        ELSE 'ALIGNED: Scale within marginal mPOAS guardrails'
    END AS governance_verdict

FROM platform_summary p
LEFT JOIN realized_channel_cm2 f ON p.channel_group = f.channel_group
LEFT JOIN {{ ref('dim_channel_incrementality_priors') }} c
    ON p.channel_group = c.channel_group AND c.market_code = 'ALL'
ORDER BY p.ad_spend_eur DESC
