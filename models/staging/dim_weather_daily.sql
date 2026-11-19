-- Dimension: Daily max temperature by geo unit (market or PLZ cluster)
SELECT
    CAST(date_day AS DATE) AS date_day,
    geo_unit_id,
    market_code,
    CAST(max_temp_celsius AS DOUBLE) AS max_temp_celsius
FROM {{ ref('raw_weather_daily') }}
