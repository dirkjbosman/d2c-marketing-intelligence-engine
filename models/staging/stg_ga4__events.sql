-- Staging: GA4 event stream normalized from raw seed
SELECT
    event_name,
    CAST(event_timestamp AS BIGINT) AS event_timestamp,
    event_id,
    transaction_id,
    ga_session_id,
    user_id,
    market_code,
    device_category,
    operating_system,
    ecommerce_transaction_id,
    CAST(ecommerce_value AS DOUBLE) AS ecommerce_value,
    payment_method,
    CAST(configurator_saved_or_sample_ordered AS BOOLEAN) AS configurator_saved_or_sample_ordered,
    CAST(step_number AS INTEGER) AS step_number,
    CAST(engaged_session_flag AS BOOLEAN) AS engaged_session_flag,
    landing_page_type,
    CAST(same_session_cm2_eur AS DOUBLE) AS same_session_cm2_eur,
    CAST(cross_device_30d_cm2_eur AS DOUBLE) AS cross_device_30d_cm2_eur,
    CAST(DATE_TRUNC('day', epoch_ms(CAST(event_timestamp AS BIGINT))) AS DATE) AS event_date
FROM {{ ref('raw_ga4_events') }}
