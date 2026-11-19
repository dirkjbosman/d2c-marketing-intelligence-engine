-- Staging: Server-Side GTM purchase event log
SELECT
    event_id,
    event_source,  -- 'backend_webhook' | 'browser_sgtm'
    transaction_id,
    market_code,
    CAST(event_timestamp AS TIMESTAMP) AS event_timestamp,
    ad_user_data_consent,
    CAST(is_new_customer AS BOOLEAN) AS is_new_customer,
    CAST(net_value_ex_vat AS DOUBLE) AS net_value_ex_vat,
    CAST(affiliate_postback_fired AS BOOLEAN) AS affiliate_postback_fired,
    external_id,
    hashed_email,
    hashed_phone,
    fbc_cookie,
    fbp_cookie,
    ttclid,
    gclid,
    gbraid,
    wbraid,
    client_ip_address
FROM {{ ref('raw_sgtm_purchase_events') }}
