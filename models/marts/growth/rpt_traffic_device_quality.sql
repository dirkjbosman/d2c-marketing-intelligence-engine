-- Section 4 — Traffic & Device Quality Report
-- =============================================
-- Segments GA4 events by device category, market, and event type to surface
-- cross-device conversion gaps and engagement quality signals.
--
-- Key stories surfaced:
--   • Desktop has higher configurator completion rate than mobile
--   • Mobile drives PDP views but under-converts to purchase (cross-device gap)
--   • Markets with low engaged_session rates despite high traffic = paid quality problem

{{
  config(
    materialized = 'table'
  )
}}

WITH event_counts AS (
    SELECT
        event_date,
        market_code,
        COALESCE(device_category, 'unknown')   AS device_category,
        COALESCE(operating_system, 'unknown')  AS operating_system,

        COUNT(*)                                                                 AS total_events,
        COUNT(DISTINCT ga_session_id)                                            AS total_sessions,

        -- Funnel step counts
        SUM(CASE WHEN event_name = 'page_view' THEN 1 ELSE 0 END)               AS page_views,
        COUNT(DISTINCT CASE WHEN event_name = 'purchase'
              THEN ga_session_id END)                                            AS purchase_sessions,
        COUNT(DISTINCT CASE WHEN configurator_saved_or_sample_ordered = TRUE
              THEN ga_session_id END)                                            AS configurator_sessions,
        COUNT(DISTINCT CASE WHEN event_name = 'begin_checkout'
              THEN ga_session_id END)                                            AS checkout_sessions,

        -- Engagement quality (GA4 engaged session flag)
        SUM(CASE WHEN engaged_session_flag = TRUE THEN 1 ELSE 0 END)            AS engaged_events,
        COUNT(DISTINCT CASE WHEN engaged_session_flag = TRUE
              THEN ga_session_id END)                                            AS engaged_sessions,

        -- CM2 quality signals
        ROUND(AVG(same_session_cm2_eur), 2)                                     AS avg_same_session_cm2_eur,
        ROUND(AVG(cross_device_30d_cm2_eur), 2)                                 AS avg_cross_device_30d_cm2_eur,
        ROUND(SUM(same_session_cm2_eur), 2)                                     AS total_same_session_cm2_eur

    FROM {{ ref('stg_ga4__events') }}
    WHERE event_date >= CURRENT_DATE - INTERVAL '30' DAY
    GROUP BY 1, 2, 3, 4
),

session_quality AS (
    SELECT
        event_date,
        market_code,
        device_category,
        operating_system,
        total_events,
        total_sessions,
        page_views,
        purchase_sessions,
        configurator_sessions,
        checkout_sessions,
        engaged_sessions,
        avg_same_session_cm2_eur,
        avg_cross_device_30d_cm2_eur,
        total_same_session_cm2_eur,

        -- Funnel conversion rates
        ROUND({{ safe_divide('configurator_sessions', 'total_sessions') }} * 100, 1)  AS config_rate_pct,
        ROUND({{ safe_divide('checkout_sessions',     'total_sessions') }} * 100, 1)  AS checkout_rate_pct,
        ROUND({{ safe_divide('purchase_sessions',     'total_sessions') }} * 100, 2)  AS purchase_cvr_pct,
        ROUND({{ safe_divide('engaged_sessions',      'total_sessions') }} * 100, 1)  AS engagement_rate_pct,

        -- Device share of sessions in this market (for cross-device gap index)
        {{ safe_divide(
            'total_sessions',
            'SUM(total_sessions) OVER (PARTITION BY event_date, market_code)'
        ) }} AS session_share_of_market,

        -- Device share of purchases in this market
        {{ safe_divide(
            'purchase_sessions',
            'SUM(purchase_sessions) OVER (PARTITION BY event_date, market_code)'
        ) }} AS purchase_share_of_market

    FROM event_counts
)

SELECT
    event_date,
    market_code,
    device_category,
    operating_system,

    -- Volume
    total_sessions,
    total_events,
    page_views,
    configurator_sessions,
    checkout_sessions,
    purchase_sessions,
    engaged_sessions,

    -- Conversion funnel
    config_rate_pct,
    checkout_rate_pct,
    purchase_cvr_pct,
    engagement_rate_pct,

    -- CM2 quality
    avg_same_session_cm2_eur,
    avg_cross_device_30d_cm2_eur,
    total_same_session_cm2_eur,

    -- Cross-device gap index (1.0 = proportional; < 1.0 = under-converts vs session share)
    ROUND(session_share_of_market  * 100, 1) AS session_share_pct,
    ROUND(purchase_share_of_market * 100, 1) AS purchase_share_pct,
    ROUND(
        {{ safe_divide('purchase_share_of_market', 'session_share_of_market') }},
        2
    ) AS cross_device_conversion_index,

    -- Traffic quality verdict
    CASE
        WHEN device_category = 'mobile'
         AND purchase_cvr_pct < 0.3
         AND total_sessions > 100
            THEN 'MOBILE_UX_GAP — checkout friction on mobile'
        WHEN engagement_rate_pct < 30.0
         AND total_sessions > 200
            THEN 'LOW_QUALITY — review paid targeting or landing pages'
        WHEN purchase_cvr_pct < 0.1
         AND total_sessions > 500
            THEN 'VOLUME_WITHOUT_CONVERSION — funnel leak'
        ELSE 'HEALTHY'
    END AS traffic_quality_verdict

FROM session_quality
ORDER BY
    event_date DESC,
    market_code,
    total_sessions DESC
