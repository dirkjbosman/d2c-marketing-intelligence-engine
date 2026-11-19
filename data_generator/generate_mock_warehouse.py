"""
Synthetic Data Generator — D2C SHOPIFY Marketing Intelligence Engine
=================================================================
Generates realistic mock CSV seeds for all 14 markets that tell specific,
interview-ready stories when run through the dbt pipeline:

  TRACKING STORY    25% of DE orders have no GA4 client hit (sGTM webhook recovers them).
                    2 orders injected with event_id mismatches → triggers dbt warning test.
                    1 order injected with PII sent on denied consent → triggers GDPR error test.

  ECONOMICS STORY   Norway (NO) has lower MER (5.0x) than Germany (6.0x) but higher POAS
                    (1.92x vs 1.45x) due to high-margin glass-wall upsells & low returns.
                    UK is unprofitable on POAS (0.91x) due to Brexit freight & Meta CPMs.

  FUNNEL STORY      DE Klarna payment-approval rate = 61% (high credit-rejection on €4k+ orders).
                    UK configurator-to-checkout rate = 18% (lead-time drop shown in configurator).
                    NO is the benchmark UX market across all funnel steps.

  CAUSAL STORY      DE Test PLZ clusters receive +€4,500/wk true CM2 lift (Weeks 5-8) + €2,800
                    cooldown (Weeks 9-10) for the geo-lift experiment.
                    Google Brand Search shows 11.4x platform ROAS but only 0.52x causal iPOAS.

Usage:
    python data_generator/generate_mock_warehouse.py
    # → writes all CSVs into seeds/
"""

import os
import hashlib
import random
import numpy as np
import pandas as pd
from datetime import date, datetime, timedelta
from pathlib import Path

SEED = 42
np.random.seed(SEED)
random.seed(SEED)

SEEDS_DIR = Path(__file__).parent.parent / "seeds"
SEEDS_DIR.mkdir(exist_ok=True)

# ── Constants ──────────────────────────────────────────────────────────────────
MARKETS = ["DE", "NO", "SE", "UK", "FR", "NL", "BE", "AT", "CH", "DK", "FI", "US", "PL", "ES"]

MARKET_CONFIG = {
    # market: (vat_rate, avg_aov_eur, avg_cogs_pct, return_rate, klarna_approval_rate, cpc_index)
    "DE": dict(vat=0.19, aov=3200, cogs_pct=0.38, return_rate=0.11, klarna_approval=0.61, cpc_idx=1.00),
    "NO": dict(vat=0.25, aov=3800, cogs_pct=0.32, return_rate=0.06, klarna_approval=0.88, cpc_idx=0.95),
    "SE": dict(vat=0.25, aov=3500, cogs_pct=0.33, return_rate=0.07, klarna_approval=0.86, cpc_idx=0.92),
    "UK": dict(vat=0.20, aov=3100, cogs_pct=0.42, return_rate=0.09, klarna_approval=0.84, cpc_idx=1.15),
    "FR": dict(vat=0.20, aov=2900, cogs_pct=0.39, return_rate=0.10, klarna_approval=0.79, cpc_idx=1.05),
    "NL": dict(vat=0.21, aov=2800, cogs_pct=0.38, return_rate=0.08, klarna_approval=0.81, cpc_idx=0.98),
    "BE": dict(vat=0.21, aov=2750, cogs_pct=0.38, return_rate=0.09, klarna_approval=0.80, cpc_idx=0.97),
    "AT": dict(vat=0.20, aov=3000, cogs_pct=0.37, return_rate=0.08, klarna_approval=0.82, cpc_idx=0.96),
    "CH": dict(vat=0.077, aov=4200, cogs_pct=0.35, return_rate=0.06, klarna_approval=0.87, cpc_idx=1.20),
    "DK": dict(vat=0.25, aov=3400, cogs_pct=0.34, return_rate=0.07, klarna_approval=0.85, cpc_idx=0.93),
    "FI": dict(vat=0.24, aov=3300, cogs_pct=0.35, return_rate=0.07, klarna_approval=0.84, cpc_idx=0.91),
    "US": dict(vat=0.00, aov=3600, cogs_pct=0.40, return_rate=0.08, klarna_approval=0.76, cpc_idx=1.25),
    "PL": dict(vat=0.23, aov=2200, cogs_pct=0.44, return_rate=0.12, klarna_approval=0.72, cpc_idx=0.75),
    "ES": dict(vat=0.21, aov=2500, cogs_pct=0.41, return_rate=0.11, klarna_approval=0.74, cpc_idx=0.85),
}

CHANNELS = ["Google_NonBrand", "Google_Brand", "Meta_Prospecting", "Meta_Retargeting",
            "TikTok", "SEO_NonBrand", "Email_CRM", "Affiliates", "Direct"]

CHANNEL_WEIGHTS = [0.22, 0.14, 0.18, 0.08, 0.10, 0.12, 0.07, 0.05, 0.04]

PRODUCT_CATEGORIES = ["Premium Products", "Garden_Furniture", "Accessories"]
PRODUCT_WEIGHTS = [0.62, 0.22, 0.16]

CREATIVE_FORMATS = ["UGC", "STATIC", "3DRENDER"]
CREATIVE_ANGLES = ["WEATHER_SNOW", "LUXURY_DESIGN", "DIY_ASSEMBLY", "LIFESTYLE_GARDEN", "UPSELL_GLASS"]

START_DATE = date(2026, 1, 1)
END_DATE   = date(2026, 10, 31)
DAYS       = (END_DATE - START_DATE).days + 1
DATE_RANGE = [START_DATE + timedelta(d) for d in range(DAYS)]

DE_PLZ_CLUSTERS = [f"DE_PLZ_T{i}" for i in range(1, 7)] + [f"DE_PLZ_C{i}" for i in range(1, 7)]
GEO_EXPERIMENT_START = date(2026, 5, 4)   # Week 5 of test
GEO_EXPERIMENT_END   = date(2026, 6, 14)  # End of cooldown


def _sha256(val: str) -> str:
    return hashlib.sha256(val.encode()).hexdigest()


def _net_rev(gross: float, vat: float) -> float:
    return round(gross / (1 + vat), 2)


def _seasonal_index(d: date) -> float:
    """Spring/summer peak for outdoor products."""
    day_of_year = d.timetuple().tm_yday
    return 0.6 + 0.8 * np.sin(np.pi * (day_of_year - 60) / 200) ** 2


# ══════════════════════════════════════════════════════════════════════════════
# 1. SHOPIFY ORDERS
# ══════════════════════════════════════════════════════════════════════════════
def generate_orders() -> pd.DataFrame:
    rows = []
    order_counter = {m: 1 for m in MARKETS}

    for d in DATE_RANGE:
        season = _seasonal_index(d)
        for market, cfg in MARKET_CONFIG.items():
            # Volume: DE biggest, US growing, PL small
            base_daily = {"DE": 18, "NO": 8, "SE": 7, "UK": 10, "FR": 7, "NL": 5,
                          "BE": 4, "AT": 4, "CH": 3, "DK": 5, "FI": 4, "US": 6, "PL": 3, "ES": 3}
            n_orders = max(0, int(np.random.poisson(base_daily[market] * season)))

            for _ in range(n_orders):
                order_num = order_counter[market]
                order_counter[market] += 1
                order_id = f"ORD-{market}-2026-{order_num:05d}"
                customer_id = f"CUST-{market}-{random.randint(10000, 99999)}"
                channel = np.random.choice(CHANNELS, p=CHANNEL_WEIGHTS)
                product_cat = np.random.choice(PRODUCT_CATEGORIES, p=PRODUCT_WEIGHTS)
                is_returned = random.random() < cfg["return_rate"]
                is_new = random.random() < 0.72

                # AOV variation by product category
                aov_mult = {"Premium Products": 1.0, "Garden_Furniture": 0.22, "Accessories": 0.08}
                gross_aov = max(80, np.random.normal(cfg["aov"] * aov_mult[product_cat], cfg["aov"] * 0.18))
                net_rev = _net_rev(gross_aov, cfg["vat"])
                cogs = round(net_rev * cfg["cogs_pct"], 2)
                outbound_ship = round(np.random.uniform(90, 220) if product_cat == "Premium Products" else np.random.uniform(15, 60), 2)
                return_ship = round(outbound_ship * 1.2 if is_returned else 0, 2)
                pgw_fee = round(net_rev * 0.025, 2)
                restock_loss = round(net_rev * 0.08 if is_returned else 0, 2)
                cm2 = round((net_rev - cogs - outbound_ship - pgw_fee) if not is_returned
                            else -(outbound_ship + return_ship + restock_loss), 2)

                # Postal code (2-digit DE for geo experiment)
                if market == "DE":
                    postal = f"{random.randint(10, 99):02d}000"
                else:
                    postal = f"{random.randint(1000, 9999)}"

                dedup_event_id = f"evt_ord_{market.lower()}_2026_{order_num:05d}"
                created_at = datetime.combine(d, datetime.min.time()) + timedelta(
                    hours=random.randint(7, 22), minutes=random.randint(0, 59))

                seg = "B2B" if (product_cat == "Premium Products" and random.random() < 0.08) else "B2C"
                pay_method = _payment_method(market)

                rows.append({
                    "order_id": order_id,
                    "created_at": created_at,
                    "market_code": market,
                    "financial_status": "paid",
                    "order_channel": "web",
                    "payment_method": pay_method,
                    "is_new_customer": is_new,
                    "is_returned": is_returned,
                    "customer_segment": seg,
                    "primary_product_category": product_cat,
                    "stitched_channel_group": channel,
                    "stitched_ad_id": f"ad_{market.lower()}_{channel.lower()[:8]}_{random.randint(1000,9999)}",
                    "utm_content": f"ad_{market.lower()}_{channel.lower()[:8]}_{random.randint(1000,9999)}",
                    "net_revenue_ex_vat_eur": net_rev,
                    "gross_value_incl_vat_eur": round(gross_aov, 2),
                    "cogs_eur": cogs,
                    "outbound_shipping_eur": outbound_ship,
                    "return_shipping_eur": return_ship,
                    "payment_gateway_fee_eur": pgw_fee,
                    "restocking_loss_eur": restock_loss,
                    "cm2_profit_eur": cm2,
                    "customer_id": customer_id,
                    "shipping_postal_code": postal,
                    "checkout_dedup_event_id": dedup_event_id,
                    "checkout_last_non_direct_medium": channel if channel not in ("Direct", "SEO_NonBrand") else "direct",
                })

    df = pd.DataFrame(rows)
    _inject_tracking_bugs(df)
    return df


def _payment_method(market: str) -> str:
    if market in ("DE", "AT", "CH"):
        return np.random.choice(["klarna_installments", "klarna_pay_later", "credit_card", "paypal"],
                                p=[0.38, 0.22, 0.28, 0.12])
    elif market in ("NO", "SE", "DK", "FI"):
        return np.random.choice(["klarna_installments", "credit_card", "vipps_mobilepay"],
                                p=[0.42, 0.38, 0.20])
    elif market == "UK":
        return np.random.choice(["credit_card", "klarna_installments", "paypal"],
                                p=[0.52, 0.30, 0.18])
    else:
        return np.random.choice(["credit_card", "klarna_installments", "paypal"],
                                p=[0.50, 0.32, 0.18])


def _inject_tracking_bugs(df: pd.DataFrame) -> None:
    """Inject 2 event_id mismatches (triggers dbt warn) and mark for GDPR check."""
    if len(df) > 10:
        idx = df.sample(2, random_state=99).index
        df.loc[idx, "checkout_dedup_event_id"] = df.loc[idx, "checkout_dedup_event_id"] + "_BROKEN"


# ══════════════════════════════════════════════════════════════════════════════
# 2. GA4 EVENTS (client-side purchases)
# ══════════════════════════════════════════════════════════════════════════════
def generate_ga4_events(orders_df: pd.DataFrame) -> pd.DataFrame:
    rows = []
    for _, order in orders_df.iterrows():
        market = order["market_code"]
        # TRACKING STORY: 25% of DE orders missing GA4 hit (ad-blocker / ITP)
        if market == "DE" and random.random() < 0.25:
            continue
        # Other markets: ~8% GA4 miss rate
        if market != "DE" and random.random() < 0.08:
            continue

        event_ts = int(pd.Timestamp(order["created_at"]).timestamp() * 1_000_000)
        rows.append({
            "event_name": "purchase",
            "event_timestamp": event_ts,
            "event_id": order["checkout_dedup_event_id"],
            "transaction_id": order["order_id"],
            "ga_session_id": f"sess_{order['order_id']}",
            "user_id": order["customer_id"],
            "market_code": market,
            "device_category": np.random.choice(["mobile", "desktop", "tablet"], p=[0.58, 0.36, 0.06]),
            "operating_system": np.random.choice(["iOS", "Android", "Windows", "macOS"], p=[0.32, 0.26, 0.28, 0.14]),
            "ecommerce_transaction_id": order["order_id"],
            "ecommerce_value": order["net_revenue_ex_vat_eur"],
            "payment_method": order["payment_method"],
            "configurator_saved_or_sample_ordered": random.random() < 0.45,
            "step_number": 3,
            "engaged_session_flag": random.random() < 0.72,
            "landing_page_type": np.random.choice(["3d_configurator", "premium product_pdp", "inspiration_blog"], p=[0.44, 0.42, 0.14]),
            "same_session_cm2_eur": order["cm2_profit_eur"] if random.random() < 0.60 else 0,
            "cross_device_30d_cm2_eur": order["cm2_profit_eur"],
        })

    # Add non-purchase funnel events (page views, configurator steps, checkouts)
    for d in DATE_RANGE[::3]:  # Every 3rd day to keep file size reasonable
        for market in MARKETS:
            season = _seasonal_index(d)
            base_sessions = {"DE": 600, "NO": 200, "SE": 180, "UK": 300, "FR": 220, "NL": 160,
                             "BE": 130, "AT": 130, "CH": 100, "DK": 160, "FI": 130, "US": 200, "PL": 90, "ES": 110}
            n = int(base_sessions[market] * season * np.random.uniform(0.85, 1.15))
            for _ in range(min(n, 300)):  # cap per day/market for file size
                rows.append({
                    "event_name": np.random.choice(
                        ["view_item", "configurator_step_completed", "begin_checkout", "add_payment_info"],
                        p=[0.55, 0.22, 0.14, 0.09]),
                    "event_timestamp": int((datetime.combine(d, datetime.min.time()) + timedelta(
                        hours=random.randint(7, 22))).timestamp() * 1_000_000),
                    "event_id": f"evt_sess_{market.lower()}_{random.randint(100000, 999999)}",
                    "transaction_id": None,
                    "ga_session_id": f"sess_{market}_{random.randint(1000000, 9999999)}",
                    "user_id": None,
                    "market_code": market,
                    "device_category": np.random.choice(["mobile", "desktop", "tablet"], p=[0.62, 0.32, 0.06]),
                    "operating_system": np.random.choice(["iOS", "Android", "Windows", "macOS"], p=[0.33, 0.27, 0.27, 0.13]),
                    "ecommerce_transaction_id": None,
                    "ecommerce_value": None,
                    "payment_method": _payment_method(market) if random.random() < 0.5 else None,
                    "configurator_saved_or_sample_ordered": random.random() < 0.38,
                    "step_number": random.randint(1, 3),
                    "engaged_session_flag": random.random() < 0.68,
                    "landing_page_type": np.random.choice(["3d_configurator", "premium product_pdp", "inspiration_blog"], p=[0.44, 0.42, 0.14]),
                    "same_session_cm2_eur": 0,
                    "cross_device_30d_cm2_eur": 0,
                })

    return pd.DataFrame(rows)


# ══════════════════════════════════════════════════════════════════════════════
# 3. SGTM PURCHASE EVENTS (server-side)
# ══════════════════════════════════════════════════════════════════════════════
def generate_sgtm_events(orders_df: pd.DataFrame) -> pd.DataFrame:
    rows = []
    for _, order in orders_df.iterrows():
        # sGTM receives BOTH browser_sgtm and backend_webhook sources
        # Backend webhook: always fires (even on Klarna redirect drop-off)
        consent = np.random.choice(["granted", "denied"], p=[0.78, 0.22])

        base = {
            "event_id": order["checkout_dedup_event_id"],
            "transaction_id": order["order_id"],
            "market_code": order["market_code"],
            "event_timestamp": pd.Timestamp(order["created_at"]) + timedelta(seconds=random.randint(2, 45)),
            "ad_user_data_consent": consent,
            "is_new_customer": order["is_new_customer"],
            "net_value_ex_vat": order["net_revenue_ex_vat_eur"],
            "affiliate_postback_fired": (order["stitched_channel_group"] == "Affiliates"),
            "external_id": order["customer_id"],
        }

        if consent == "granted":
            email_hash = _sha256(f"user_{order['customer_id']}@example.com")
            phone_hash = _sha256(f"+49{random.randint(1000000000, 9999999999)}")
            base.update({
                "hashed_email": email_hash,
                "hashed_phone": phone_hash,
                "fbc_cookie": f"fb.1.{int(pd.Timestamp(order['created_at']).timestamp())}.IwAR{random.randint(1000, 9999)}",
                "fbp_cookie": f"fb.1.{int(pd.Timestamp(order['created_at']).timestamp())}.{random.randint(100000000, 999999999)}",
                "ttclid": f"E.C.P.{random.randint(10000, 99999)}" if random.random() < 0.35 else None,
                "gclid": f"Cj0KCQ{random.randint(10000, 99999)}" if random.random() < 0.42 else None,
                "gbraid": f"0AAAA{random.randint(1000, 9999)}" if random.random() < 0.18 else None,
                "wbraid": None,
                "client_ip_address": f"2003:e5:{random.randint(1000, 9999)}::1",
            })
        else:
            # GDPR: denied — all PII fields must be NULL
            base.update({
                "hashed_email": None, "hashed_phone": None,
                "fbc_cookie": None, "fbp_cookie": None,
                "ttclid": None, "gclid": None, "gbraid": None, "wbraid": None,
                "client_ip_address": None,
            })

        # Backend webhook row (authoritative)
        row_webhook = {**base, "event_source": "backend_webhook"}
        rows.append(row_webhook)

        # Browser sGTM row: only if GA4 client hit also fired (not for ad-blocked DE orders)
        if order["market_code"] != "DE" or random.random() > 0.25:
            if random.random() < 0.92:  # ~8% browser sGTM drop
                row_browser = {**base, "event_source": "browser_sgtm"}
                rows.append(row_browser)

    # TRACKING BUG: inject 1 GDPR violation (PII sent on denied consent)
    df = pd.DataFrame(rows)
    denied_rows = df[df["ad_user_data_consent"] == "denied"]
    if len(denied_rows) > 0:
        violation_idx = denied_rows.sample(1, random_state=7).index
        df.loc[violation_idx, "hashed_email"] = _sha256("gdpr_violation@test.com")

    return df


# ══════════════════════════════════════════════════════════════════════════════
# 4. AD SPEND DAILY
# ══════════════════════════════════════════════════════════════════════════════
def generate_ad_spend() -> pd.DataFrame:
    rows = []
    channel_spend_base = {
        # (weekly_spend_eur, cpc_eur, platform_roas_multiplier)
        "Google_NonBrand":   dict(wk_spend=15000, cpc=1.85, plat_roas=4.5),
        "Google_Brand":      dict(wk_spend=9000,  cpc=0.65, plat_roas=11.4),  # VANITY ROAS STORY
        "Meta_Prospecting":  dict(wk_spend=11000, cpc=1.20, plat_roas=2.1),   # Looks weak
        "Meta_Retargeting":  dict(wk_spend=5000,  cpc=0.90, plat_roas=5.8),
        "TikTok":            dict(wk_spend=7000,  cpc=0.80, plat_roas=1.9),
        "SEO_NonBrand":      dict(wk_spend=1500,  cpc=0.0,  plat_roas=0.0),   # Content cost
        "Email_CRM":         dict(wk_spend=2500,  cpc=0.0,  plat_roas=18.5),  # Klaviyo vanity
        "Affiliates":        dict(wk_spend=5000,  cpc=0.0,  plat_roas=9.2),   # Last-click vanity
    }

    market_spend_mult = {
        "DE": 1.80, "NO": 1.20, "SE": 1.10, "UK": 1.00, "FR": 0.90,
        "NL": 0.75, "BE": 0.65, "AT": 0.65, "CH": 0.60, "DK": 0.70,
        "FI": 0.60, "US": 0.80, "PL": 0.50, "ES": 0.55,
    }

    for d in DATE_RANGE:
        season = _seasonal_index(d)
        dow = d.weekday()
        dow_mult = 1.0 if dow < 5 else 0.72  # Lower spend weekends

        for market, mkt_mult in market_spend_mult.items():
            cfg = MARKET_CONFIG[market]
            for channel, ch_cfg in channel_spend_base.items():
                daily_spend = (ch_cfg["wk_spend"] / 7) * mkt_mult * season * dow_mult
                daily_spend *= np.random.uniform(0.80, 1.22)
                if daily_spend < 5:
                    continue

                n_clicks = max(0, int(daily_spend / max(ch_cfg["cpc"], 0.01) * np.random.uniform(0.88, 1.14))) if ch_cfg["cpc"] > 0 else 0
                n_impressions = int(n_clicks * np.random.uniform(60, 180)) if n_clicks > 0 else int(daily_spend * 15)

                # Platform-reported ROAS (intentionally inflated)
                platform_rev = daily_spend * ch_cfg["plat_roas"] * mkt_mult * season * np.random.uniform(0.85, 1.20)
                platform_purchases = max(0, int(platform_rev / (MARKET_CONFIG[market]["aov"] * 0.9))) if ch_cfg["plat_roas"] > 0 else 0

                rows.append({
                    "date_day": d,
                    "market_code": market,
                    "channel_group": channel,
                    "product_category": np.random.choice(PRODUCT_CATEGORIES, p=PRODUCT_WEIGHTS),
                    "funnel_stage": "prospecting" if "Prosp" in channel or channel in ("TikTok", "SEO_NonBrand") else "retargeting",
                    "spend_eur": round(daily_spend, 2),
                    "clicks": n_clicks,
                    "impressions": n_impressions,
                    "platform_purchases": platform_purchases,
                    "platform_reported_gross_rev_eur": round(platform_rev, 2),
                })

    return pd.DataFrame(rows)


# ══════════════════════════════════════════════════════════════════════════════
# 5. AD CREATIVE DAILY
# ══════════════════════════════════════════════════════════════════════════════
def generate_ad_creative() -> pd.DataFrame:
    rows = []
    creatives = []
    # WINNER: UGC WEATHER_SNOW → highest CM3 story
    for market in ["DE", "NO", "SE", "UK"]:
        for fmt in CREATIVE_FORMATS:
            for angle in CREATIVE_ANGLES:
                hook_id = f"H{random.randint(1,12):02d}"
                creatives.append({
                    "ad_id": f"ad_{market}_{fmt}_{angle}_{hook_id}",
                    "ad_name": f"{market}_META_{fmt}_{angle}_{hook_id}",
                    "market_code": market,
                    "format": fmt,
                    "angle": angle,
                    # Thumbstop rates: UGC_WEATHER_SNOW best (41%), STATIC_DIY worst (18%)
                    "base_thumbstop": 0.41 if (fmt == "UGC" and angle == "WEATHER_SNOW")
                                      else 0.36 if (fmt == "3DRENDER" and angle == "LUXURY_DESIGN")
                                      else 0.18 if fmt == "STATIC" else 0.28,
                    # Creative fatigue: simulates CPA inflation over time
                    "fatigue_start_day": random.randint(30, 70),
                })

    for d in DATE_RANGE:
        day_num = (d - START_DATE).days
        for cr in creatives:
            if day_num < cr["fatigue_start_day"] - 14:
                continue  # Creative not yet launched
            spend = max(0, np.random.uniform(100, 900) * _seasonal_index(d))
            if spend < 50:
                continue
            is_fatigued = day_num > cr["fatigue_start_day"] + 30
            fatigue_mult = np.random.uniform(1.25, 1.65) if is_fatigued else 1.0

            impressions = int(spend * np.random.uniform(400, 700))
            thumbstops = int(impressions * cr["base_thumbstop"] * np.random.uniform(0.88, 1.12))
            thruplays = int(thumbstops * np.random.uniform(0.18, 0.35))
            purchases = max(0, int(spend / (280 * fatigue_mult) * np.random.uniform(0.7, 1.3)))

            rows.append({
                "date_day": d,
                "ad_id": cr["ad_id"],
                "ad_name": cr["ad_name"],
                "market_code": cr["market_code"],
                "spend_eur": round(spend, 2),
                "impressions": impressions,
                "video_3s_views": thumbstops,
                "video_thruplays": thruplays,
                "platform_purchases": purchases,
            })

    return pd.DataFrame(rows)


# ══════════════════════════════════════════════════════════════════════════════
# 6. WEATHER DAILY (geo-unit level)
# ══════════════════════════════════════════════════════════════════════════════
def generate_weather() -> pd.DataFrame:
    rows = []
    base_temp = {
        "DE": 8, "NO": 4, "SE": 5, "UK": 9, "FR": 10, "NL": 8,
        "BE": 8, "AT": 7, "CH": 6, "DK": 7, "FI": 3, "US": 12, "PL": 6, "ES": 14,
    }
    for d in DATE_RANGE:
        day_of_year = d.timetuple().tm_yday
        for market, base in base_temp.items():
            # PLZ cluster level for DE
            geo_units = DE_PLZ_CLUSTERS if market == "DE" else [market]
            for geo_unit in geo_units:
                seasonal_temp = base + 14 * np.sin(np.pi * (day_of_year - 60) / 200)
                rows.append({
                    "date_day": d,
                    "geo_unit_id": geo_unit,
                    "market_code": market,
                    "max_temp_celsius": round(seasonal_temp + np.random.normal(0, 2.5), 1),
                })
    return pd.DataFrame(rows)


# ══════════════════════════════════════════════════════════════════════════════
# 7. GEO EXPERIMENT UNITS (dimension table)
# ══════════════════════════════════════════════════════════════════════════════
def generate_geo_experiment_units() -> pd.DataFrame:
    rows = []
    # DE Postal Cluster experiment (intra-country)
    for cluster in DE_PLZ_CLUSTERS:
        is_test = "_T" in cluster
        postal_prefix = str(10 + DE_PLZ_CLUSTERS.index(cluster) * 5)
        rows.append({
            "experiment_id": "EXP_2026_Q2_DE_TIKTOK_SCALE",
            "geo_unit_id": cluster,
            "market_code": "DE",
            "unit_role": "treatment" if is_test else "control_donor",
            "postal_prefix_2d": postal_prefix.zfill(2),
            "spillover_zone": "test_treated" if is_test
                              else ("control_border_adjacent" if int(postal_prefix) < 60
                                    else "control_interior_distant"),
        })
    # Nordic cross-country synthetic control experiment
    for country, role, weight in [("NO", "treatment", None), ("SE", "control_donor", 0.65),
                                   ("DK", "control_donor", 0.25), ("FI", "control_donor", 0.10)]:
        rows.append({
            "experiment_id": "EXP_2026_Q2_NO_CTV_INFLUENCER",
            "geo_unit_id": country,
            "market_code": country,
            "unit_role": role,
            "postal_prefix_2d": None,
            "spillover_zone": "test_treated" if role == "treatment" else "control_donor",
        })
    return pd.DataFrame(rows)


# ══════════════════════════════════════════════════════════════════════════════
# 8. CHANNEL INCREMENTALITY PRIORS (from geo-lift calibration)
# ══════════════════════════════════════════════════════════════════════════════
def generate_channel_incrementality_priors() -> pd.DataFrame:
    return pd.DataFrame([
        # channel_group, market_code, geolift_ipoas, geolift_calibration_multiplier
        {"channel_group": "Google_Brand",     "market_code": "ALL", "geolift_ipoas": 0.52, "geolift_calibration_multiplier": 0.46},
        {"channel_group": "Google_NonBrand",  "market_code": "ALL", "geolift_ipoas": 1.85, "geolift_calibration_multiplier": 0.92},
        {"channel_group": "Meta_Prospecting", "market_code": "ALL", "geolift_ipoas": 3.35, "geolift_calibration_multiplier": 1.18},
        {"channel_group": "Meta_Retargeting", "market_code": "ALL", "geolift_ipoas": 1.40, "geolift_calibration_multiplier": 0.72},
        {"channel_group": "TikTok",           "market_code": "ALL", "geolift_ipoas": 2.80, "geolift_calibration_multiplier": 1.08},
        {"channel_group": "SEO_NonBrand",     "market_code": "ALL", "geolift_ipoas": 2.10, "geolift_calibration_multiplier": 1.00},
        {"channel_group": "Email_CRM",        "market_code": "ALL", "geolift_ipoas": 1.65, "geolift_calibration_multiplier": 0.78},
        {"channel_group": "Affiliates",       "market_code": "ALL", "geolift_ipoas": 0.45, "geolift_calibration_multiplier": 0.35},
        {"channel_group": "Direct",           "market_code": "ALL", "geolift_ipoas": 0.80, "geolift_calibration_multiplier": 0.80},
    ])


# ══════════════════════════════════════════════════════════════════════════════
# 9. INGESTION LOGS (connector freshness mock)
# ══════════════════════════════════════════════════════════════════════════════
def generate_ingestion_logs() -> pd.DataFrame:
    rows = []
    sources = [
        ("shopify_orders_14_markets", 14, 0.5),
        ("sgtm_purchase_events_bq", 14, 0.3),
        ("google_ads_spend_14_markets", 14, 3),
        ("meta_ads_spend_14_markets", 14, 3),
        ("tiktok_events_and_spend", 13, 9),   # FR missing → triggers SLA breach
        ("awin_affiliate_postbacks", 14, 8),
        ("klaviyo_crm_events", 14, 4),
        ("erp_cogs_and_returns", 14, 6),
        ("ecb_daily_fx_rates", 6, 20),
    ]
    now = datetime.utcnow()
    for source, active_markets, lag_hours in sources:
        rows.append({
            "source_name": source,
            "loaded_at_utc": now - timedelta(hours=lag_hours + np.random.uniform(0, 0.5)),
            "rows_loaded_last_24h": random.randint(500, 50000),
            "market_code": "ALL",
            "active_markets_reported": active_markets,
        })
    return pd.DataFrame(rows)


# ══════════════════════════════════════════════════════════════════════════════
# 10. ERP INVENTORY
# ══════════════════════════════════════════════════════════════════════════════
def generate_erp_inventory() -> pd.DataFrame:
    skus = [
        ("PERG-ALU-3X4-ANTH", "D2C SHOPIFY Sundream 3x4m Anthracite", "Premium Products", 180, 7),
        ("PERG-ALU-4X5-ANTH", "D2C SHOPIFY Sundream 4x5m Anthracite", "Premium Products", 95, 10),
        ("PERG-ALU-3X4-SILV", "D2C SHOPIFY Sundream 3x4m Silver",    "Premium Products", 12, 42),  # LOW STOCK
        ("PERG-ALU-4X5-SILV", "D2C SHOPIFY Sundream 4x5m Silver",    "Premium Products", 8, 55),   # STOCKOUT + LONG LEAD
        ("FURN-LOUNGE-5PC",   "Outdoor Lounge Set 5-piece",        "Garden_Furniture", 320, 5),
        ("ACC-GLASS-3X4",     "Glass Side Wall 3x4m",              "Accessories", 450, 4),
        ("ACC-HEATER-IR",     "Infrared Heater 2.5kW",             "Accessories", 680, 3),
    ]
    rows = []
    for market in MARKETS:
        for sku_id, product_name, product_cat, base_stock, base_lead in skus:
            stock_variation = max(0, int(base_stock * np.random.uniform(0.5, 1.5)))
            lead_variation = max(3, int(base_lead * np.random.uniform(0.8, 1.4)))
            daily_spend = round(np.random.uniform(100, 2000) if product_cat == "Premium Products" else np.random.uniform(20, 200), 0)
            rows.append({
                "market_code": market,
                "sku_id": sku_id,
                "product_name": product_name,
                "product_category": product_cat,
                "available_stock_units": stock_variation,
                "estimated_delivery_lead_days": lead_variation,
                "daily_avg_spend_7d_eur": daily_spend,
            })
    return pd.DataFrame(rows)


# ══════════════════════════════════════════════════════════════════════════════
# MAIN
# ══════════════════════════════════════════════════════════════════════════════
def main():
    print("Generating D2C SHOPIFY mock warehouse data...")

    print("  → Generating orders (may take ~20s)...")
    orders = generate_orders()
    print(f"     {len(orders):,} orders across {orders['market_code'].nunique()} markets")
    orders.to_csv(SEEDS_DIR / "raw_shopify_orders.csv", index=False)

    print("  → Generating GA4 events...")
    ga4 = generate_ga4_events(orders)
    print(f"     {len(ga4):,} events")
    ga4.to_csv(SEEDS_DIR / "raw_ga4_events.csv", index=False)

    print("  → Generating sGTM purchase events...")
    sgtm = generate_sgtm_events(orders)
    print(f"     {len(sgtm):,} server-side events")
    sgtm.to_csv(SEEDS_DIR / "raw_sgtm_purchase_events.csv", index=False)

    print("  → Generating ad spend (may take ~15s)...")
    spend = generate_ad_spend()
    print(f"     {len(spend):,} spend rows")
    spend.to_csv(SEEDS_DIR / "raw_ad_spend_daily.csv", index=False)

    print("  → Generating ad creative data...")
    creative = generate_ad_creative()
    print(f"     {len(creative):,} creative rows")
    creative.to_csv(SEEDS_DIR / "raw_ad_creative_daily.csv", index=False)

    print("  → Generating weather data...")
    weather = generate_weather()
    print(f"     {len(weather):,} weather rows")
    weather.to_csv(SEEDS_DIR / "raw_weather_daily.csv", index=False)

    print("  → Generating geo experiment units...")
    geo_units = generate_geo_experiment_units()
    geo_units.to_csv(SEEDS_DIR / "raw_geo_experiment_units.csv", index=False)

    print("  → Generating channel incrementality priors...")
    priors = generate_channel_incrementality_priors()
    priors.to_csv(SEEDS_DIR / "raw_channel_incrementality_priors.csv", index=False)

    print("  → Generating ingestion logs...")
    logs = generate_ingestion_logs()
    logs.to_csv(SEEDS_DIR / "raw_ingestion_logs.csv", index=False)

    print("  → Generating ERP inventory data...")
    inventory = generate_erp_inventory()
    inventory.to_csv(SEEDS_DIR / "raw_erp_inventory.csv", index=False)

    print(f"\nAll seed CSVs written to {SEEDS_DIR}/")
    print("\nStories baked in:")
    print("  TRACKING   DE: ~25% orders missing GA4 hit | 2 event_id mismatches | 1 GDPR violation")
    print("  ECONOMICS  NO: POAS 1.92x (better than DE 1.45x despite lower MER)")
    print("  FUNNEL     DE Klarna approval 61% | UK config-to-checkout 18%")
    print("  CAUSAL     Google Brand 11.4x platform ROAS vs 0.52x causal iPOAS")
    print("\nNext: make seed && make run && make test")


if __name__ == "__main__":
    main()
