-- Section 1 — Tracking Health Audit
-- Reconciles backend orders (ground truth) against GA4 client-side and sGTM server-side streams.
-- Outputs per-order deduplication status, EMQ score, GDPR compliance flag, and pipeline latency.
{{
  config(
    materialized = 'table',
    unique_key = 'transaction_id'
  )
}}

WITH backend_orders AS (
    SELECT
        order_id AS transaction_id,
        CAST(created_at AS DATE) AS order_date,
        created_at AS backend_timestamp,
        market_code,
        order_channel,
        payment_method,
        net_revenue_ex_vat_eur,
        checkout_dedup_event_id,
        checkout_last_non_direct_medium
    FROM {{ ref('fct_orders') }}
),

frontend_ga4 AS (
    SELECT
        ecommerce_transaction_id AS transaction_id,
        event_id AS client_event_id,
        user_id AS client_external_id,
        ecommerce_value AS client_reported_net_value,
        device_category AS device_type,
        operating_system AS os,
        epoch_ms(event_timestamp) AS client_timestamp
    FROM {{ ref('stg_ga4__events') }}
    WHERE event_name = 'purchase'
      AND ecommerce_transaction_id IS NOT NULL
    QUALIFY ROW_NUMBER() OVER (
        PARTITION BY ecommerce_transaction_id
        ORDER BY event_timestamp ASC
    ) = 1
),

serverside_sgtm AS (
    SELECT
        transaction_id,
        COUNT(DISTINCT event_id) AS distinct_server_event_ids,
        MAX(CASE WHEN event_source = 'backend_webhook' THEN event_id END) AS webhook_event_id,
        MAX(CASE WHEN event_source = 'browser_sgtm'   THEN event_id END) AS browser_sgtm_event_id,
        -- Prioritise authoritative backend_webhook row
        FIRST(hashed_email     ORDER BY CASE WHEN event_source = 'backend_webhook' THEN 1 ELSE 2 END, event_timestamp) AS hashed_email,
        FIRST(hashed_phone     ORDER BY CASE WHEN event_source = 'backend_webhook' THEN 1 ELSE 2 END, event_timestamp) AS hashed_phone,
        FIRST(fbc_cookie       ORDER BY CASE WHEN event_source = 'backend_webhook' THEN 1 ELSE 2 END, event_timestamp) AS fbc_cookie,
        FIRST(fbp_cookie       ORDER BY CASE WHEN event_source = 'backend_webhook' THEN 1 ELSE 2 END, event_timestamp) AS fbp_cookie,
        FIRST(ttclid           ORDER BY CASE WHEN event_source = 'backend_webhook' THEN 1 ELSE 2 END, event_timestamp) AS ttclid,
        FIRST(gclid            ORDER BY CASE WHEN event_source = 'backend_webhook' THEN 1 ELSE 2 END, event_timestamp) AS gclid,
        FIRST(gbraid           ORDER BY CASE WHEN event_source = 'backend_webhook' THEN 1 ELSE 2 END, event_timestamp) AS gbraid,
        FIRST(wbraid           ORDER BY CASE WHEN event_source = 'backend_webhook' THEN 1 ELSE 2 END, event_timestamp) AS wbraid,
        FIRST(client_ip_address ORDER BY CASE WHEN event_source = 'backend_webhook' THEN 1 ELSE 2 END, event_timestamp) AS client_ip_address,
        FIRST(ad_user_data_consent ORDER BY CASE WHEN event_source = 'backend_webhook' THEN 1 ELSE 2 END, event_timestamp) AS ad_user_data_consent,
        FIRST(is_new_customer  ORDER BY CASE WHEN event_source = 'backend_webhook' THEN 1 ELSE 2 END, event_timestamp) AS is_new_customer,
        FIRST(net_value_ex_vat ORDER BY CASE WHEN event_source = 'backend_webhook' THEN 1 ELSE 2 END, event_timestamp) AS net_value_ex_vat,
        FIRST(affiliate_postback_fired ORDER BY CASE WHEN event_source = 'backend_webhook' THEN 1 ELSE 2 END, event_timestamp) AS affiliate_postback_fired,
        FIRST(external_id      ORDER BY CASE WHEN event_source = 'backend_webhook' THEN 1 ELSE 2 END, event_timestamp) AS server_external_id,
        FIRST(event_timestamp  ORDER BY CASE WHEN event_source = 'backend_webhook' THEN 1 ELSE 2 END, event_timestamp) AS server_timestamp
    FROM {{ ref('stg_sgtm__purchase_events') }}
    WHERE transaction_id IS NOT NULL
    GROUP BY 1
)

SELECT
    b.transaction_id,
    b.order_date,
    b.market_code,
    b.order_channel,
    b.payment_method,
    f.device_type,
    f.os,

    -- A. Hybrid Stream Coverage & Deduplication Status
    f.client_event_id,
    s.webhook_event_id,
    s.browser_sgtm_event_id,
    CASE
        WHEN f.client_event_id IS NOT NULL
             AND s.webhook_event_id IS NOT NULL
             AND f.client_event_id = s.webhook_event_id
             AND s.distinct_server_event_ids = 1 THEN '1_healthy_hybrid_deduped'
        WHEN (f.client_event_id IS DISTINCT FROM s.webhook_event_id
             AND f.client_event_id IS NOT NULL
             AND s.webhook_event_id IS NOT NULL)
             OR COALESCE(s.distinct_server_event_ids, 0) > 1 THEN '2_critical_event_id_mismatch'
        WHEN f.client_event_id IS NULL
             AND s.webhook_event_id IS NOT NULL THEN '3_webhook_recovered_no_client_hit'
        WHEN f.client_event_id IS NOT NULL
             AND s.webhook_event_id IS NULL THEN '4_warning_webhook_dropped'
        ELSE '5_critical_untracked_order'
    END AS tracking_health_status,

    -- B. Value parity: sGTM vs. backend within €1
    ABS(COALESCE(s.net_value_ex_vat, 0) - b.net_revenue_ex_vat_eur) <= 1.00 AS is_net_value_accurate,

    -- C. SHA-256 Hashing Integrity ('e3b0c442...' = SHA-256 of empty string — catches GTM hashing bugs)
    (LENGTH(s.hashed_email) = 64
     AND s.hashed_email != 'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855'
    ) AS has_valid_em_hash,
    (LENGTH(s.hashed_phone) = 64
     AND s.hashed_phone != 'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855'
    ) AS has_valid_ph_hash,
    (f.client_external_id = s.server_external_id) AS is_external_id_matched,
    (s.is_new_customer IS NOT NULL) AS has_new_customer_flag,

    -- D. Event Match Quality (EMQ) Score 0–100 for consented users
    CASE
        WHEN s.ad_user_data_consent = 'granted' THEN
            (CASE WHEN s.hashed_email IS NOT NULL THEN 35 ELSE 0 END) +
            (CASE WHEN s.hashed_phone IS NOT NULL THEN 20 ELSE 0 END) +
            (CASE WHEN (s.fbc_cookie IS NOT NULL OR s.gclid IS NOT NULL
                        OR s.gbraid IS NOT NULL OR s.wbraid IS NOT NULL
                        OR s.ttclid IS NOT NULL) THEN 20 ELSE 0 END) +
            (CASE WHEN s.fbp_cookie IS NOT NULL THEN 10 ELSE 0 END) +
            (CASE WHEN s.server_external_id IS NOT NULL THEN 10 ELSE 0 END) +
            (CASE WHEN s.client_ip_address IS NOT NULL THEN 5 ELSE 0 END)
        ELSE NULL
    END AS consented_emq_score,

    -- E. Affiliate cannibalization (affiliate fired despite paid search last click)
    CASE
        WHEN b.checkout_last_non_direct_medium IN ('Google_NonBrand', 'Google_Brand', 'cpc', 'paid_social')
             AND COALESCE(s.affiliate_postback_fired, FALSE) = TRUE
        THEN TRUE ELSE FALSE
    END AS affiliate_cannibalization_flag,

    -- F. GDPR Violation Flag — MUST ALWAYS BE FALSE
    CASE
        WHEN s.ad_user_data_consent = 'denied'
             AND (s.hashed_email IS NOT NULL
                  OR s.hashed_phone IS NOT NULL
                  OR s.fbc_cookie IS NOT NULL
                  OR s.ttclid IS NOT NULL)
        THEN TRUE ELSE FALSE
    END AS gdpr_violation_flag,

    -- G. Pipeline latency (seconds between client hit and webhook settlement)
    CASE
        WHEN f.client_timestamp IS NOT NULL AND s.server_timestamp IS NOT NULL
        THEN CAST(EPOCH(s.server_timestamp) - EPOCH(f.client_timestamp) AS INTEGER)
        ELSE NULL
    END AS client_to_webhook_latency_sec

FROM backend_orders b
LEFT JOIN frontend_ga4 f    ON b.transaction_id = f.transaction_id
LEFT JOIN serverside_sgtm s ON b.transaction_id = s.transaction_id
