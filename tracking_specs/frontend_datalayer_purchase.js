/**
 * Section 1 — Front-End DataLayer Push (Order Confirmation Page)
 *
 * Complete normalized dataLayer for a D2C SHOPIFY purchase event.
 * All values are injected server-side by the template engine — never hash PII in JS.
 *
 * Key responsibilities:
 *  1. Prevents ecommerce state bleed via null-clear on SPA navigation.
 *  2. Shared event_id passed identically to browser pixels AND sGTM webhook
 *     for ad platform deduplication.
 *  3. customer_metrics.is_new_customer drives Google New Customer Acquisition
 *     goal and Meta value-based bidding separation.
 *  4. Net ex-VAT value used for all bidding signals (not gross VAT-inflated revenue).
 *  5. attribution_guard suppresses affiliate pixels (Awin/Impact) when the last
 *     non-direct click was paid search or paid social.
 *  6. marketing_ids preserves gclid/gbraid/wbraid/fbclid/ttclid from localStorage
 *     (persisted at landing by checkout_attribute_persister.js).
 */

window.dataLayer = window.dataLayer || [];

// Step 1 — Clear prior ecommerce state to prevent SPA bleed
window.dataLayer.push({ ecommerce: null });

// Step 2 — Full purchase push (all values injected server-side by template engine)
window.dataLayer.push({
  event: "purchase",

  // CRITICAL: shared identically with browser pixels AND sGTM backend webhook
  // Format: evt_ord_{market_iso}_{year}_{order_number}
  event_id: "evt_ord_de_2026_08841",

  market_code: "DE",
  language_code: "de",

  // 1. Customer & Bidding Signals (Google New Customer Acquisition + Meta VBB)
  customer_metrics: {
    is_new_customer: true,              // 0 prior completed orders in backend
    customer_lifetime_orders: 1,
    payment_method: "klarna_installments"
  },

  // 2. First-Party Click IDs (read from localStorage / 1st-party cookies via persister script)
  //    Needed because Safari ITP caps JS cookies at 7 days (product buyers take 14-45 days).
  marketing_ids: {
    gclid: "Cj0KCQiA_DE_EXAMPLE",
    gbraid: "0AAAAAD_IOS_APP_TO_WEB",   // iOS 14.5+ Google App-to-Web click ID
    wbraid: null,                        // iOS Web-to-Web (not present in this session)
    fbclid: "IwAR2x9_DE_EXAMPLE",
    ttclid: "E.C.P.Ct8B_DE_EXAMPLE",
    awin_awc: "12345_1795005000_abcde"  // Awin affiliate click ID (suppressed below)
  },
  attribution_guard: {
    last_non_direct_medium: "cpc",
    suppress_affiliate_pixel: true      // GTM trigger exception: skip Awin tag on paid clicks
  },

  // 3. Normalized & SHA-256 Hashed PII (hashed server-side — never in browser JS)
  //    Maps to: Google Enhanced Conversions, Meta CAPI user_data, TikTok Events API
  user_data: {
    external_id: "cust_de_994812",
    sha256_email_address: "8d969eef6ecad3c29a3a629280e686cf0c3f5d5a86aff3ca12020c923adc6c92",
    sha256_phone_number:  "4b227777d4dd1fc61c6f884f48641d02b4d121d3fd328cb08b5531fcacdabf8a",
    address: {
      sha256_first_name: "a1b2c3d4e5f6a1b2c3d4e5f6a1b2c3d4e5f6a1b2c3d4e5f6a1b2c3d4e5f6a1b2",
      sha256_last_name:  "9f8e7d6c5b4a9f8e7d6c5b4a9f8e7d6c5b4a9f8e7d6c5b4a9f8e7d6c5b4a9f8e",
      country: "DE",
      postal_code: "10115"   // Postal code is non-PII per GDPR — plain text OK
    }
  },

  // 4. GA4 Ecommerce — net ex-VAT value for fair cross-market ROAS (19% DE VAT stripped)
  ecommerce: {
    transaction_id: "ORD-DE-2026-08841",
    value: 2940.34,              // NET ex-VAT (€3,499 ÷ 1.19)
    gross_value: 3499.00,        // Gross incl. VAT (for internal reconciliation only)
    tax: 558.66,                 // VAT amount
    shipping: 149.00,
    currency: "EUR",
    coupon: "SPRING2026",
    items: [
      {
        item_id:        "PERG-ALU-3X4-ANTH",
        item_name:      "D2C SHOPIFY Sundream 3x4m Anthracite",
        item_category:  "Premium Products",
        item_category2: "Aluminium",
        item_variant:   "3x4m / Anthracite",
        price:          2940.34,  // Unit price ex-VAT
        quantity:       1
      }
    ]
  }
});
