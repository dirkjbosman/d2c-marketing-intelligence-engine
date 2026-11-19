-- Dimension: Geo-Lift calibrated causal priors by channel
-- Outputs from Section 3 geo-lift and CRM holdout experiments.
-- geolift_calibration_multiplier scales attributed CM2 to causal CM2.
SELECT
    channel_group,
    market_code,
    CAST(geolift_ipoas AS DOUBLE) AS geolift_ipoas,
    CAST(geolift_calibration_multiplier AS DOUBLE) AS geolift_calibration_multiplier
FROM {{ ref('raw_channel_incrementality_priors') }}
