-- Section 2 — Automated What / Why / Action KPI Anomaly Digest
-- Z-score comparison of rolling 3-day actuals against 28-day baseline.
-- Checks tracking health FIRST to avoid blaming marketing for data pipeline outages.
{{
  config(materialized = 'table')
}}

WITH blended AS (
    SELECT
        date_day,
        market_code,
        product_category,
        SUM(cm3_contribution_profit_eur) AS cm3_eur,
        SUM(total_ad_spend_eur) / NULLIF(SUM(total_paid_clicks), 0) AS blended_cpc_eur,
        SUM(cm2_pre_marketing_eur) / NULLIF(SUM(total_ad_spend_eur), 0) AS poas,
        SUM(returned_orders) * 1.0 / NULLIF(SUM(total_orders), 0) AS return_rate,
        AVG(tracking_capture_rate_pct) AS tracking_capture_pct
    FROM {{ ref('mart_daily_marketing_economics') }}
    GROUP BY 1, 2, 3
),

baseline AS (
    SELECT
        market_code,
        product_category,
        AVG(poas) AS avg_28d_poas,
        STDDEV(poas) AS std_28d_poas,
        AVG(blended_cpc_eur) AS avg_28d_cpc,
        AVG(return_rate) AS avg_28d_return_rate,
        AVG(tracking_capture_pct) AS avg_28d_tracking_capture_pct
    FROM blended
    WHERE date_day BETWEEN CURRENT_DATE - INTERVAL '31' DAY
                       AND CURRENT_DATE - INTERVAL '4'  DAY
    GROUP BY 1, 2
),

recent_3d AS (
    SELECT
        market_code,
        product_category,
        SUM(cm3_contribution_profit_eur) AS recent_cm3_eur,
        SUM(cm2_pre_marketing_eur) / NULLIF(SUM(total_ad_spend_eur), 0) AS recent_poas,
        SUM(total_ad_spend_eur) / NULLIF(SUM(total_paid_clicks), 0) AS recent_cpc,
        SUM(returned_orders) * 1.0 / NULLIF(SUM(total_orders), 0) AS recent_return_rate,
        AVG(tracking_capture_rate_pct) AS recent_tracking_capture_pct
    FROM {{ ref('mart_daily_marketing_economics') }}
    WHERE date_day >= CURRENT_DATE - INTERVAL '3' DAY
    GROUP BY 1, 2
)

SELECT
    r.market_code,
    r.product_category,
    ROUND(r.recent_poas, 2)      AS current_3d_poas,
    ROUND(b.avg_28d_poas, 2)     AS baseline_28d_poas,
    ROUND((r.recent_poas - b.avg_28d_poas) / NULLIF(b.std_28d_poas, 0), 2) AS poas_z_score,
    ROUND(r.recent_tracking_capture_pct, 1) AS tracking_capture_pct,

    -- 1. WHAT HAPPENED
    CASE
        WHEN (r.recent_poas - b.avg_28d_poas) / NULLIF(b.std_28d_poas, 0) <= -1.5
            THEN 'ALERT: ' || r.market_code || ' ' || r.product_category ||
                 ' POAS dropped to ' || ROUND(r.recent_poas, 2) ||
                 'x (vs ' || ROUND(b.avg_28d_poas, 2) || 'x baseline)'
        WHEN (r.recent_poas - b.avg_28d_poas) / NULLIF(b.std_28d_poas, 0) >= 1.5
            THEN 'OPPORTUNITY: ' || r.market_code || ' ' || r.product_category ||
                 ' POAS surged to ' || ROUND(r.recent_poas, 2) || 'x'
        ELSE 'NORMAL'
    END AS what_happened,

    -- 2. WHY IT HAPPENED (Tracking outage checked FIRST)
    CASE
        WHEN r.recent_tracking_capture_pct < 92.0
            THEN 'DATA PIPELINE ALERT: Tracking capture fell to ' ||
                 r.recent_tracking_capture_pct || '% — audit sGTM/webhooks before adjusting spend.'
        WHEN r.recent_cpc > b.avg_28d_cpc * 1.15
            THEN 'Traffic inflation: Blended CPC rose +' ||
                 ROUND((r.recent_cpc / b.avg_28d_cpc - 1) * 100) || '% (auction pressure).'
        WHEN r.recent_poas < b.avg_28d_poas * 0.85
             AND r.recent_cpc <= b.avg_28d_cpc * 1.15
            THEN 'Funnel friction: CVR decline — check Klarna/checkout approval rates or GTM breakage.'
        WHEN r.recent_return_rate > b.avg_28d_return_rate * 1.25
            THEN 'Margin erosion: Return rate spiked — check delivery lead times and product quality.'
        ELSE 'Multi-factor variance'
    END AS why_it_happened,

    -- 3. RECOMMENDED ACTION
    CASE
        WHEN r.recent_tracking_capture_pct < 92.0
            THEN 'Hold spend decisions. Run audit_tracking_integrity before any budget changes.'
        WHEN r.recent_cpc > b.avg_28d_cpc * 1.15
            THEN 'Tighten tROAS floors on Non-Brand Search. Rotate fatigued Meta prospecting creatives.'
        WHEN (r.recent_poas - b.avg_28d_poas) / NULLIF(b.std_28d_poas, 0) >= 1.5
            THEN 'Unlock +15% incremental daily budget cap while marginal POAS remains above 1.5x.'
        ELSE 'Maintain current pacing.'
    END AS recommended_action

FROM recent_3d r
JOIN baseline b
    ON r.market_code = b.market_code
    AND r.product_category = b.product_category
WHERE ABS((r.recent_poas - b.avg_28d_poas) / NULLIF(b.std_28d_poas, 0)) >= 1.5
   OR r.recent_tracking_capture_pct < 92.0
