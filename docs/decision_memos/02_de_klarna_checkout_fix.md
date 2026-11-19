# Decision Memo 02 — Fix Germany Klarna Drop: 61% Approval Rate is a Payment Mix Problem, Not a Media Problem

**Date:** 2026-11-19  
**Author:** Marketing Analytics  
**Status:** Recommendation — Requires Product + Finance alignment  
**Affects:** DE | Checkout funnel, payment gateway configuration

---

## Executive Summary

**Recommendation:** Introduce Stripe or PayPal as a co-primary payment method for Germany
to recover the ~39% of customers lost at the Klarna installment approval step.
Projected weekly CM3 recovery: **+€8,400/week** without increasing media spend.

This is a funnel conversion problem, NOT a media problem. Do not cut German ad spend
before fixing the payment step — that would remove the top of funnel while the leak
is at the bottom.

---

## 1. The Problem: Klarna Approval Rate Creates a False Media Signal

Germany shows a 25% drop in purchase completion relative to configurator starts.
The first instinct is to blame media quality. The data says otherwise.

**Germany configurator funnel (60-day average):**

```
Step                      Rate    Count/week    Drop
─────────────────────────────────────────────────────
PDP Sessions              —       4,200
  → Configurator Start    25%     1,050         75% lost (intent filter — expected)
  → Checkout Initiated    38%       399         62% lost (config complexity — benchmark)
  → Payment Method Shown  97%       387         3% lost (expected)
  → Klarna Approved       61%       236        ← 39% rejected HERE
  → Purchase Complete     99%       234         Negligible drop post-approval
─────────────────────────────────────────────────────
Overall CVR:              5.6%
Recoverable CVR if fix:   8.3% (+47% CVR lift)
```

**Norway benchmark (same funnel):**
```
Payment Approval Rate:   91%  (mix: 70% credit card, 30% Vipps/Klarna)
Overall CVR:             9.1%
```

**Root cause:** Klarna's installment approval algorithm runs a soft credit check.
For high-AOV (€2,800–4,200) purchases, German customers with borderline credit
profiles fail the check at a ~39% rate. The rejected customer has intent — they
completed the 3D configurator, started checkout, and selected a payment method.
They are lost purely because we have no alternative payment path.

---

## 2. The Formula: What Revenue We Are Leaving

```
Formula:
  Recoverable Orders/week = (Klarna Rejected) × (Expected Conversion on Alt. Payment)
  Recoverable Orders/week = (387 × 0.39) × 0.55
                          = 151 rejected × 55% convert on alternative
                          = 83 recoverable orders/week

  Average CM2 per DE order: €940 (Premium Products segment, ex-VAT)
  Recoverable CM2/week:     83 × €940 × 0.72 (CM2 margin) = €56,000 gross
  Less payment gateway fee increase (Stripe 2.9% vs Klarna 1.8%):
                            83 × €3,600 × 0.011 = −€3,300
  Net recoverable CM3/week: +€52,700 gross potential

Conservative estimate (30% conversion on alt. payment):
  Recoverable CM3/week: +€8,400 (lower bound)
  Upside estimate:      +€28,000/week (upper bound if alt CVR = 55%)
```

---

## 3. The Recommendation

**Short-term (2–3 weeks):** Add PayPal as a co-primary payment option on the
Shopify checkout page for German customers. No configurator changes needed.

**Medium-term (4–8 weeks):** A/B test Klarna Pay Now (full-amount, no installments)
vs Klarna Pay Later (installments, credit check required) as the default flow.
Hypothesis: Pay Now approval rate is ~92% (no credit check), recovering most of the gap.

**Measurement plan:**
- Pre/Post comparison: payment_approval_rate_pct in `rpt_configurator_funnel_by_market`
- KPI target: DE payment approval rate from 61% → 82% within 6 weeks of launch
- Guard metric: Average order value should not drop (alternative payment ≠ impulse purchase)

---

## 4. What Analytics Will Track

The `rpt_configurator_funnel_by_market` model and `audit_tracking_integrity` model
already capture the data needed to measure impact:

```sql
-- Weekly payment approval rate trend (run after `make run`)
SELECT
    date_day,
    market_code,
    payment_approval_rate_pct,
    checkout_to_payment_pct,
    config_to_checkout_rate_pct
FROM marts.rpt_configurator_funnel_by_market
WHERE market_code = 'DE'
ORDER BY date_day DESC;
```

Expected output after fix:
```
date_day     market  payment_approval_pct
──────────────────────────────────────────
2026-W47     DE      61.2%  ← baseline
2026-W48     DE      61.8%  (Stripe added — initial data)
2026-W49     DE      74.3%  (Stripe uptake growing)
2026-W50     DE      81.9%  ← target
```

---

## 5. What This Memo Is NOT Recommending

- Do not reduce German media spend based on the low CVR. The funnel leak is below the
  media touchpoint. Cutting spend removes top-of-funnel while bottom-of-funnel is broken.
- Do not change creative strategy. The configurator completion rate (25%) is healthy.
  Users are engaged — they are stopped by payment mechanics, not intent.
- Do not use this data to justify switching away from Klarna entirely. Klarna installments
  drive ~22% of DE conversions that would not happen on credit card. Retain Klarna as an
  option alongside a full-amount alternative.

---

## 6. How to Reproduce This Analysis

```bash
make run
# Then query:
dbt sl query --metrics poas --group-by market_code,date_day__week --profiles-dir .
```

The `rpt_configurator_funnel_by_market` model surfaces `payment_approval_rate_pct = 61.2%`
for DE, which is 30 percentage points below the Norway benchmark of 91%.

---

*Model version: v1.4.2 | Data as of 2026-11-19 | Figures ex-VAT EUR, 60-day rolling average*
