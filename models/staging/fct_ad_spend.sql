-- Fact: Daily ad spend by market, channel, and product
SELECT
    CAST(date_day AS DATE) AS date_day,
    market_code,
    channel_group,
    product_category,
    funnel_stage,
    CAST(spend_eur AS DOUBLE) AS spend_eur,
    CAST(clicks AS BIGINT) AS clicks,
    CAST(impressions AS BIGINT) AS impressions,
    CAST(platform_purchases AS BIGINT) AS platform_purchases,
    CAST(platform_reported_gross_rev_eur AS DOUBLE) AS platform_reported_gross_rev_eur
FROM {{ ref('raw_ad_spend_daily') }}
