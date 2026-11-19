-- Section 4 — Creative Performance & Fatigue Matrix
-- Joins ad platform engagement metrics with backend-realized CM2 via stitched_ad_id.
-- Applies Section 3's geo-lift calibration multiplier so upper-funnel video creatives
-- get fair credit despite cookie loss.
-- Story: UGC WEATHER_SNOW is WINNER_SCALE; STATIC DIY_ASSEMBLY should be paused.
{{
  config(materialized = 'table')
}}

WITH creative_telemetry AS (
    SELECT
        market_code,
        -- Parse structured ad naming convention: {MKT}_{CHANNEL}_{FORMAT}_{ANGLE}_{HOOK}
        SPLIT_PART(ad_name, '_', 3) AS creative_format,   -- 'UGC', 'STATIC', '3DRENDER'
        SPLIT_PART(ad_name, '_', 4) AS messaging_angle,   -- 'WEATHER_SNOW', 'DIY_ASSEMBLY', etc.
        ad_id,
        ad_name,
        SUM(spend_eur)         AS spend_eur,
        SUM(impressions)       AS impressions,
        SUM(video_3s_views)    AS thumbstops,
        SUM(video_thruplays)   AS thruplays,
        -- Fatigue: compare last-7d CPA vs lifetime CPA (>30% inflation = fatigued)
        SUM(spend_eur)  FILTER (WHERE date_day >= CURRENT_DATE - INTERVAL '7'  DAY) AS spend_7d,
        SUM(platform_purchases) FILTER (WHERE date_day >= CURRENT_DATE - INTERVAL '7' DAY) AS purchases_7d,
        SUM(platform_purchases) AS platform_purchases_total
    FROM {{ ref('fct_ad_creative_daily') }}
    WHERE date_day >= CURRENT_DATE - INTERVAL '60' DAY
    GROUP BY 1, 2, 3, 4, 5
),

creative_backend_cm2 AS (
    SELECT
        o.stitched_ad_id AS ad_id,
        SUM(o.cm2_profit_eur) AS observed_cm2_eur,
        -- Scale by geo-lift calibration factor for upper-funnel fair attribution
        SUM(o.cm2_profit_eur * COALESCE(c.geolift_calibration_multiplier, 1.0)) AS calibrated_incremental_cm2_eur
    FROM {{ ref('fct_orders') }} o
    LEFT JOIN {{ ref('dim_channel_incrementality_priors') }} c
        ON o.market_code = c.market_code OR c.market_code = 'ALL'
        AND o.stitched_channel_group = c.channel_group
    WHERE o.is_returned = FALSE
      AND o.customer_segment = 'B2C'
    GROUP BY 1
)

SELECT
    t.market_code,
    t.creative_format,
    t.messaging_angle,
    t.ad_name,
    ROUND(t.spend_eur, 0) AS spend_eur,
    ROUND(t.thumbstops * 100.0 / NULLIF(t.impressions, 0), 1) AS thumbstop_rate_pct,
    ROUND(t.thruplays * 100.0 / NULLIF(t.thumbstops, 0), 1) AS hold_rate_pct,
    ROUND(COALESCE(b.calibrated_incremental_cm2_eur, 0) / NULLIF(t.spend_eur, 0), 2) AS creative_poas,
    ROUND(COALESCE(b.calibrated_incremental_cm2_eur, 0) - t.spend_eur, 0) AS creative_cm3_eur,
    -- Fatigue signal
    CASE
        WHEN (t.spend_7d / NULLIF(t.purchases_7d, 0)) > (t.spend_eur / NULLIF(t.platform_purchases_total, 0)) * 1.30
             AND t.spend_eur > 5000 THEN 'FATIGUED_REFRESH_HOOK'
        WHEN COALESCE(b.calibrated_incremental_cm2_eur, 0) / NULLIF(t.spend_eur, 0) >= 1.50
            THEN 'WINNER_SCALE'
        ELSE 'HOLD_OR_ITERATE'
    END AS creative_action
FROM creative_telemetry t
LEFT JOIN creative_backend_cm2 b ON t.ad_id = b.ad_id
WHERE t.spend_eur >= 2000
ORDER BY creative_cm3_eur DESC
