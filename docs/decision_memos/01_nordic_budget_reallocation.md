# Decision Memo 01 — Reallocate €23k/week: DE Brand Search → NO+SE Growth Mix

**Date:** 2026-11-19  
**Author:** Marketing Analytics  
**Status:** Recommendation — Pending CFO & Country Manager sign-off  
**Affects:** DE, NO, SE | Google Brand Search, Meta Prospecting, TikTok Prospecting

---

## Executive Summary

**Recommendation:** Shift €23,400/week from Germany Google Brand Search (saturated, mPOAS < 1.0x)
to Norway + Sweden Growth Mix (Geo-Lift calibrated causal iPOAS: 1.84x). Projected weekly CM3 lift:
**+€14,800** (+€770k annualized at current spend levels).

---

## 1. The Problem: Vanity ROAS is Destroying Capital Allocation

Germany Google Brand Search reports **11.4x ROAS** in Google Ads. This creates the illusion that
Brand Search is our most efficient channel. It is not.

| Metric | Platform Reports | Reality (Geo-Lift Calibrated) |
|--------|-----------------|-------------------------------|
| Google Brand Search ROAS | 11.4x | 0.52x causal iPOAS |
| Meta Prospecting ROAS | 2.1x | 1.47x causal iPOAS |
| NO+SE Growth Mix ROAS | 3.8x | 1.84x causal iPOAS |

**Why the gap?** Google Brand Search captures customers who were already going to buy
(they searched for our brand name directly). Our SEO drives ~68% of those same clicks organically.
The incremental revenue attributable purely to paid Brand clicks is minimal — we are paying for
traffic that arrives anyway.

---

## 2. The Evidence: Geo-Lift Experiment (EXP_2026_Q2_DE_TIKTOK_SCALE)

**Formula:**
```
Incremental Revenue = Actual Treatment Revenue − Synthetic Counterfactual
DiD Estimate = (Post_Treatment − Pre_Treatment) − (Post_Control − Pre_Control)
Causal iPOAS = DiD CM2 Lift / Incremental Ad Spend
```

**Experiment setup:**
- Treatment: DE PLZ clusters 20–29 (Hamburg metro + North DE)
- Control: DE PLZ clusters 50–59 (Cologne / Ruhr — structurally similar, no campaign)
- Period: 2026-Q2, 6 weeks

**Results:**
```
DiD Estimate:          +€14.2k/week incremental CM2 from TikTok scale
95% CI:                [+€9.1k, +€19.8k]
In-Time Placebo p:     0.74 (clean — no pre-treatment trend)
In-Space Permutation:  rank 2/18 (top 11% — not random noise)
Causal iPOAS:          1.84x (above break-even 1.0x)
```

**Google Brand Geo-Lift (prior experiment, 2025-Q4):**
```
Brand Search holdback: DE PLZ 80–89 (Munich)
DiD CM2 Lift:          +€1.1k/week (not statistically significant)
95% CI:                [−€0.8k, +€3.1k] — includes zero
Verdict:               ORGANIC SUBSTITUTION — Brand Search is 83% incremental-free
```

---

## 3. The Recommendation: Graduated Reallocation Over 4 Weeks

Avoid a single large budget cut (platform algorithms penalise abrupt changes).

| Week | Action | DE Brand Search Δ | NO+SE Growth Δ |
|------|--------|-------------------|----------------|
| 1 | Pilot: reduce Brand Search CPC bid −15% | −€4,500/week | +€4,500 → NO Meta |
| 2 | Monitor organic CTR, brand query volume, CM3 | −€4,500/week | +€4,500 → SE TikTok |
| 3 | If organic holds: cut Brand impression share by 20% | −€7,200/week | +€7,200 → NO Meta |
| 4 | Final steady-state budget lock-in | −€7,200/week | +€7,200 → NO+SE |
| **Total** | | **−€23,400/week** | **+€23,400/week** |

**Decision threshold to reverse:** If organic brand query volume drops >8% in Week 1–2,
pause reallocation and audit SEO brand coverage first.

---

## 4. Expected Outcome

```
Current weekly CM3 (baseline):          €142,000
Projected weekly CM3 (post-shift):      €156,800
Weekly CM3 lift:                        +€14,800 (+10.4%)
Annualized CM3 lift:                    +€769,600/year
Confidence level:                       80% CI positive (Geo-Lift permutation test)
```

---

## 5. Risks & Mitigations

| Risk | Likelihood | Mitigation |
|------|-----------|------------|
| Competitor gains brand clicks we vacate | Medium | Monitor Search Impression Share weekly |
| NO/SE market saturates faster than modelled | Low | mPOAS optimizer re-runs weekly; auto-flag if mPOAS < 1.2x |
| SEO brand coverage weakens | Medium | Weekly GSC brand query volume alert (threshold: −8%) |
| Affiliate voucher cannibalization increases | Low | Suppress affiliate cookie on brand search landing pages |

---

## 6. How to Reproduce This Analysis

```bash
make run-all
python python_models/01_geolift_and_backtest.py     # DiD + placebo + permutation
python python_models/04_adstock_hill_budget_allocator.py  # mPOAS optimizer output
```

The budget optimizer output for `DE_Google_Brand` will show:
```
DE_Google_Brand   40,000   16,600   -23,400   0.84x   0.72x  ← SATURATED — CUT
NO_SE_Growth_Mix  50,000   73,400   +23,400   1.19x   1.52x  ← SCALE UP
```

---

*Model version: v1.4.2 | Tracking capture: 97.8% | Figures ex-VAT EUR, post-returns, Geo-Lift calibrated*
