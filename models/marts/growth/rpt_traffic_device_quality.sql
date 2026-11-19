-- Section 4 — Traffic & Device Quality Report
-- =============================================
-- Segments GA4 sessions by device category and traffic source.
-- Identifies bot/low-quality traffic (sub-1s sessions with purchases)
-- and cross-device conversion gaps (desktop configurator → mobile checkout).
--
-- Key stories surfaced:
--   • Desktop has 3× longer session duration → higher configurator completion rate
--   • Mobile drives ~55% of PDP views but only ~22% of purchases (cross-device gap)
--   • Bot traffic flag: order placed with session_duration_seconds < 2 (impossible UX)
--   • Channel quality: TikTok drives highest mobile-only sessions with low checkout rate

WITH ga4_sessions AS (
    SELECT
        event_date,
        market_code,
        -- Device category from GA4 event parameters
        COALESCE(device_category, 'unknown')                AS device_category,
        -- Traffic source from UTM / channel grouping
        COALESCE(traffic_source, 'direct')                  AS traffic_source,

        COUNT(DISTINCT session_id)                          AS total_sessions,
        COUNT(DISTINCT CASE WHEN event_name = 'page_view'
              AND page_path LIKE '%/products/%'
              THEN session_id END)                          AS pdp_sessions,
        COUNT(DISTINCT CASE WHEN event_name = 'configurator_start'
              THEN session_id END)                          AS configurator_sessions,
        COUNT(DISTINCT CASE WHEN event_name = 'begin_checkout'
              THEN session_id END)                          AS checkout_sessions,
        COUNT(DISTINCT CASE WHEN event_name = 'purchase'
              THEN session_id END)                          AS purchase_sessions,

        -- Session quality metrics
        AVG(session_duration_seconds)                       AS avg_session_duration_s,
        AVG(page_views_per_session)                         AS avg_page_views,

        -- Bot / low-quality traffic flags
        COUNT(DISTINCT CASE
              WHEN event_name = 'purchase'
               AND session_duration_seconds < 2
              THEN session_id END)                          AS suspicious_purchase_sessions,

        -- Engaged sessions (GA4 definition: > 10s OR 2+ page views OR conversion)
        COUNT(DISTINCT CASE
              WHEN session_duration_seconds >= 10
                OR page_views_per_session >= 2
                OR event_name = 'purchase'
              THEN session_id END)                          AS engaged_sessions

    FROM {{ ref('stg_ga4__events') }}
    WHERE event_date >= CURRENT_DATE - INTERVAL '30' DAY
    GROUP BY 1, 2, 3, 4
),

session_quality AS (
    SELECT
        event_date,
        market_code,
        device_category,
        traffic_source,
        total_sessions,
        pdp_sessions,
        configurator_sessions,
        checkout_sessions,
        purchase_sessions,
        avg_session_duration_s,
        avg_page_views,
        suspicious_purchase_sessions,
        engaged_sessions,

        -- Conversion funnel rates
        {{ safe_divide('pdp_sessions',           'total_sessions')        }} AS pdp_rate,
        {{ safe_divide('configurator_sessions',  'pdp_sessions')          }} AS pdp_to_config_rate,
        {{ safe_divide('checkout_sessions',      'configurator_sessions') }} AS config_to_checkout_rate,
        {{ safe_divide('purchase_sessions',      'checkout_sessions')     }} AS checkout_to_purchase_rate,
        {{ safe_divide('purchase_sessions',      'total_sessions')        }} AS overall_conversion_rate,

        -- Quality scores
        {{ safe_divide('engaged_sessions',       'total_sessions')        }} AS engagement_rate,
        {{ safe_divide('suspicious_purchase_sessions', 'purchase_sessions') }} AS bot_purchase_rate,

        -- Cross-device gap: mobile PDP share vs mobile purchase share (computed at market level below)
        ROUND(avg_session_duration_s, 1)                                      AS avg_session_duration_s_rounded

    FROM ga4_sessions
),

-- Cross-device gap: how much does each device over/under-index on purchases vs PDP views?
device_index AS (
    SELECT
        event_date,
        market_code,
        device_category,
        traffic_source,

        -- Device's share of total PDP sessions in this market
        {{ safe_divide(
            'pdp_sessions',
            'SUM(pdp_sessions) OVER (PARTITION BY event_date, market_code, traffic_source)'
        ) }} AS pdp_share_of_market,

        -- Device's share of total purchases in this market
        {{ safe_divide(
            'purchase_sessions',
            'SUM(purchase_sessions) OVER (PARTITION BY event_date, market_code, traffic_source)'
        ) }} AS purchase_share_of_market,

        total_sessions,
        pdp_sessions,
        configurator_sessions,
        checkout_sessions,
        purchase_sessions,
        avg_session_duration_s_rounded  AS avg_session_duration_s,
        avg_page_views,
        pdp_rate,
        pdp_to_config_rate,
        config_to_checkout_rate,
        checkout_to_purchase_rate,
        overall_conversion_rate,
        engagement_rate,
        bot_purchase_rate,
        suspicious_purchase_sessions

    FROM session_quality
)

SELECT
    event_date,
    market_code,
    device_category,
    traffic_source,

    -- Raw counts
    total_sessions,
    pdp_sessions,
    configurator_sessions,
    checkout_sessions,
    purchase_sessions,
    suspicious_purchase_sessions,
    engaged_sessions,

    -- Funnel rates (rounded for readability)
    ROUND(pdp_rate * 100, 1)                    AS pdp_rate_pct,
    ROUND(pdp_to_config_rate * 100, 1)          AS pdp_to_config_rate_pct,
    ROUND(config_to_checkout_rate * 100, 1)     AS config_to_checkout_rate_pct,
    ROUND(checkout_to_purchase_rate * 100, 1)   AS checkout_to_purchase_rate_pct,
    ROUND(overall_conversion_rate * 100, 2)     AS overall_conversion_rate_pct,

    -- Quality signals
    ROUND(engagement_rate * 100, 1)             AS engagement_rate_pct,
    ROUND(bot_purchase_rate * 100, 2)           AS bot_purchase_rate_pct,
    avg_session_duration_s,
    ROUND(avg_page_views, 1)                    AS avg_page_views,

    -- Cross-device gap index (1.0 = proportional; < 1.0 = under-converts vs PDP share)
    ROUND(pdp_share_of_market * 100, 1)         AS pdp_share_pct,
    ROUND(purchase_share_of_market * 100, 1)    AS purchase_share_pct,
    ROUND(
        {{ safe_divide('purchase_share_of_market', 'pdp_share_of_market') }},
        2
    )                                           AS cross_device_conversion_index,

    -- Traffic quality verdict
    CASE
        WHEN bot_purchase_rate > 0.05
            THEN 'BOT_RISK — audit GA4 filter config'
        WHEN engagement_rate < 0.30 AND traffic_source NOT IN ('direct', 'email')
            THEN 'LOW_QUALITY — review paid targeting'
        WHEN device_category = 'mobile'
         AND config_to_checkout_rate < 0.15
            THEN 'MOBILE_UX_GAP — checkout friction on mobile'
        WHEN overall_conversion_rate < 0.005
         AND total_sessions > 500
            THEN 'VOLUME_WITHOUT_CONVERSION — funnel leak'
        ELSE 'HEALTHY'
    END                                         AS traffic_quality_verdict

FROM device_index
ORDER BY
    event_date DESC,
    market_code,
    total_sessions DESC
