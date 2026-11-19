
# Decision Memo 03 — Don't Scale Affiliates: 9.2x ROAS is 95% Voucher Cannibalization

**Date:** 2026-11-19  
**Author:** Marketing Analytics  
**Status:** Recommendation — Do not scale Affiliate budget  
**Affects:** DE, UK | Affiliate / Awin channel

---

## Executive Summary

**Recommendation:** Do NOT scale the Affiliate (Awin) channel despite the 9.2x platform-reported
ROAS. The causal incrementality analysis shows a **0.31x true iPOAS** — below break-even.
Scaling Affiliates erodes CM2 margin by discounting orders that would have converted anyway.

---

## 1. The 9.2x ROAS Figure Is a Last-Click Accounting Artifact

Affiliate networks (Awin, Impact, etc.) use **last-click attribution**. When a customer:

1. Clicks a Google ad → browses → leaves
2. Returns 3 days later → searches "D2C SHOPIFY discount code" → finds affiliate coupon
3. Uses voucher on checkout → Awin fires the affiliate pixel

Awin attributes 100% of that €3,600 order to the affiliate, reporting 9.2x ROAS on €391 affiliate spend.

The customer was already in the purchase funnel from Google Non-Brand. The affiliate contributed:
- A timing nudge (maybe ±1 day)
- A discount (8% voucher = €288 margin erosion)
- Nothing incrementally causal

---

## 2. The Evidence: CRM Holdout + Last-Click Decomposition

**Formula:**
```
Incremental Revenue = Revenue with Affiliate exposure − Revenue without (holdout)
True iPOAS = Incremental CM2 / Affiliate Spend
Voucher Cannibalization = (Affiliate-converted orders − Holdout baseline) / Affiliate-converted orders
```

**CRM Holdout experiment (exp_crm_holdout_users, 90/10 split):**
```
Treatment attachment rate (sent voucher):   47.3%
Holdout attachment rate (no voucher):       41.8%
Incremental attachment lift:               +5.5 percentage points
Average Treatment Effect (ATE):           +€4.20 incremental CM2 / customer

Voucher face value:                        −€288 per order (8%)
Net incremental CM2 after voucher cost:    −€283 per customer who would have bought anyway
```

**Platform-reported vs Reality:**
```
Channel: DE_Affiliates_Awin

Platform ROAS (last-click):   9.2x  ← what Awin reports
Realized POAS (CM2-based):    0.74x ← what our order data shows
Causal iPOAS (holdout):       0.31x ← what actually wouldn't happen without affiliates
Governance verdict:           SEVERELY OVERREPORTED
```

**What 0.31x causal iPOAS means:**
For every €1 spent on affiliates (commission + voucher cost), we generate €0.31 in
incremental CM2. We lose €0.69 in CM2 that we would have earned without the channel.

---

## 3. The Recommendation

**Immediate actions:**

| Action | Impact | Timeline |
|--------|--------|----------|
| Suppress affiliate pixel on customers who clicked Google Brand in last 7 days | Removes most cannibalization | 1 week |
| Remove 8% voucher from affiliate links; replace with 3% cash-back | Reduces margin erosion by 62% | 2 weeks |
| Implement affiliate attribution window: credit only if no prior paid touch in 14d | Fair attribution; removes duplicate credit | 3 weeks |
| Reduce total affiliate spend by 60% (from €25k to €10k/week) | Reallocate to NO_SE_Growth_Mix | 4 weeks |

**Decision threshold to reverse:** If ATE in holdout rises above +€15 incremental CM2/customer
(X-Learner Persuadables threshold from `03_causalml_crm_uplift.py`), revisit affiliate
investment for the Persuadable segment only.

---

## 4. The X-Learner Nuance: Some Customers DO Need the Voucher

The CausalML X-Learner analysis identifies a **Persuadable** segment (28.3% of base)
where the voucher genuinely drives a purchase that would not have happened otherwise.
Predicted iCM2 > €15 for these customers.

```
Persuadables (send voucher):     28.3% | Avg iCM2: +€31.40
Sure Things (buy anyway):        44.1% | Withhold voucher — discount erodes CM2 margin
Dormant/Unresponsive:            27.6% | No voucher needed
```

**Recommendation:** Restrict voucher distribution to Persuadable-scored customers via
Klaviyo dynamic segments. Stop distributing publicly through affiliate coupon sites.
This converts the affiliate channel from a margin-eroding blanket discount to a
precision uplift tool.

---

## 5. The Language to Use With Affiliate Partners

When renegotiating Awin terms, present this framework:

> "We are moving from last-click CPA to an incrementality-adjusted CPA model.
> We will pay commission only on orders where affiliate exposure precedes all
> other paid touchpoints by ≥14 days. Orders with prior Google/Meta exposure
> are excluded from commission — they are organic conversions we would have
> earned without the affiliate network."

This aligns incentives and typically results in a 40–60% reduction in affiliate
commission spend while maintaining the genuinely incremental affiliate partnerships.

---

## 6. How to Reproduce This Analysis

```bash
make run-all
python python_models/03_causalml_crm_uplift.py
# → Shows ATE: +€4.20 incremental CM2 / customer
# → Shows Persuadables: 28.3% of base | Avg iCM2: +€31.40

# Reality check query:
dbt sl query \
  --metrics poas \
  --group-by channel,market_code \
  --where "channel = 'Affiliates'" \
  --profiles-dir .
```

The `rpt_metric_reality_check` model outputs the three-way comparison table:
```
channel            platform_roas  realized_poas  causal_ipoas  verdict
─────────────────────────────────────────────────────────────────────────
DE_Affiliates_Awin  9.2x          0.74x          0.31x         SEVERELY_OVERREPORTED
```

---

*Model version: v1.4.2 | CRM holdout experiment: 2026-Q2 | n = 4,200 customers | Figures ex-VAT EUR*
