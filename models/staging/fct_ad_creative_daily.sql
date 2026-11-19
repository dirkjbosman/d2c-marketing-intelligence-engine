-- Fact: Daily ad creative performance metrics
SELECT
    CAST(date_day AS DATE) AS date_day,
    ad_id,
    ad_name,
    market_code,
    CAST(spend_eur AS DOUBLE) AS spend_eur,
    CAST(impressions AS BIGINT) AS impressions,
    CAST(video_3s_views AS BIGINT) AS video_3s_views,
    CAST(video_thruplays AS BIGINT) AS video_thruplays,
    CAST(platform_purchases AS BIGINT) AS platform_purchases
FROM {{ ref('raw_ad_creative_daily') }}
