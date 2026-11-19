/**
 * Section 1 — Checkout Attribute Persister
 *
 * Executed on Cart / Checkout Initiation (begin_checkout event).
 * Persists all first-party click IDs, consent state, and tracking context
 * into Shopify cart.attributes (or headless checkout session metadata).
 *
 * WHY THIS IS CRITICAL:
 * If a buyer pays via Klarna / PayPal / Sofort and closes the browser before
 * being redirected back to the Thank-You page, neither GTM nor browser sGTM fires.
 * The backend orders/paid webhook reads these persisted attributes and sends them
 * directly to sGTM — so conversions are captured regardless of redirect success.
 *
 * Also handles Safari ITP: product buyers take 14-45 days to decide,
 * exceeding Safari's 7-day JS cookie cap on cross-site tracking parameters.
 */

(function persistCheckoutTrackingAttributes() {
  'use strict';

  // ── Helper: Read first-party cookie ──────────────────────────────────────────
  function getCookie(name) {
    const match = document.cookie.match(new RegExp('(^| )' + name + '=([^;]+)'));
    return match ? decodeURIComponent(match[2]) : '';
  }

  // ── Helper: Read Consent Mode v2 state ───────────────────────────────────────
  function getConsentState(signal) {
    try {
      return window.google_tag_data?.ics?.entries?.[signal]?.update ?? 'denied';
    } catch (_) {
      return 'denied';
    }
  }

  // ── Capture all 1st-party signals ────────────────────────────────────────────
  const payload = {
    _dedup_event_id: `evt_${crypto.randomUUID()}`,  // Deterministic from checkout token in production

    // Google click IDs (gclid for standard, gbraid for iOS app-to-web, wbraid for iOS web-to-web)
    _gclid:  localStorage.getItem('pgx_gclid')  || getCookie('_gcl_aw')?.split('.')[2] || '',
    _gbraid: localStorage.getItem('pgx_gbraid') || '',
    _wbraid: localStorage.getItem('pgx_wbraid') || '',

    // Meta click IDs & cookies
    _fbclid: localStorage.getItem('pgx_fbclid') || '',
    _fbp:    getCookie('_fbp') || '',
    _fbc:    getCookie('_fbc') || localStorage.getItem('pgx_fbclid')
              ? `fb.1.${Date.now()}.${localStorage.getItem('pgx_fbclid')}`
              : getCookie('_fbc') || '',

    // TikTok click ID
    _ttclid: localStorage.getItem('pgx_ttclid') || getCookie('ttclid') || '',

    // Awin affiliate click ID
    _awin_awc: getCookie('awc') || '',

    // Attribution metadata for sGTM routing
    _last_non_direct_medium: localStorage.getItem('pgx_last_medium') || 'direct',
    _suppress_affiliate_pixel: ['Google_NonBrand', 'Google_Brand', 'Meta_Prospecting',
      'Meta_Retargeting', 'TikTok'].includes(localStorage.getItem('pgx_last_medium'))
      ? 'true' : 'false',

    // Consent Mode v2 state (sGTM routes PII fields based on this)
    _consent_ad_storage:      getConsentState('ad_storage'),
    _consent_ad_user_data:    getConsentState('ad_user_data'),
    _consent_ad_personalization: getConsentState('ad_personalization'),
    _consent_analytics_storage:  getConsentState('analytics_storage'),

    // Device context (for sGTM user_agent matching)
    _client_user_agent: navigator.userAgent.substring(0, 200),
  };

  // ── Persist to Shopify cart.attributes (Shopify Plus / Liquid stores) ─────────
  fetch('/cart/update.js', {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ attributes: payload }),
    keepalive: true,  // Survives browser navigation
  }).catch(function(err) {
    console.warn('[PGX Tracking] Cart attribute persist failed:', err);
  });

  // ── Also persist to sessionStorage as fallback for headless checkouts ─────────
  try {
    sessionStorage.setItem('pgx_checkout_tracking', JSON.stringify(payload));
  } catch (_) {}

})();

// ── Landing Page: Capture and persist click IDs on first page load ────────────
(function captureClickIds() {
  'use strict';
  const params = new URLSearchParams(window.location.search);
  const store = window.localStorage;

  const capture = {
    pgx_gclid:       params.get('gclid'),
    pgx_gbraid:      params.get('gbraid'),
    pgx_wbraid:      params.get('wbraid'),
    pgx_fbclid:      params.get('fbclid'),
    pgx_ttclid:      params.get('ttclid'),
    pgx_last_medium: params.get('utm_medium') || null,
  };

  Object.entries(capture).forEach(([key, value]) => {
    if (value) store.setItem(key, value);
  });
})();
