"""
Section 3 — Cross-Country Synthetic Control + In-Space Permutation Test
=======================================================================
Tests whether the Norway (NO) CTV + Influencer campaign generated true
incremental CM2, using SE/DK/FI as donor countries.

Outputs:
  1. Synthetic Control weights (SE, DK, FI)
  2. 4-week incremental CM2 lift and iPOAS for Norway
  3. In-Space Permutation Test (non-parametric p-value)
"""

import sys
from pathlib import Path

import duckdb
import numpy as np
import pandas as pd
import statsmodels.formula.api as smf
from scipy.optimize import minimize

DB_PATH = Path(__file__).parent.parent / "target" / "d2c_shopify.duckdb"
np.random.seed(10)


def load_nordic_panel(db: duckdb.DuckDBPyConnection) -> pd.DataFrame:
    return db.execute("""
        SELECT date_day, market_code, SUM(cm2_profit_eur) AS cm2_eur
        FROM main_marts.exp_geo_incrementality_panel
        WHERE experiment_id = 'EXP_2026_Q2_NO_CTV_INFLUENCER'
        GROUP BY 1, 2
        ORDER BY 1, 2
    """).df()


def build_weekly_pivot(df: pd.DataFrame) -> pd.DataFrame:
    df["week"] = pd.to_datetime(df["date_day"]).dt.isocalendar().week.astype(int)
    wk = df.groupby(["market_code", "week"])["cm2_eur"].sum().reset_index()
    return wk.pivot(index="week", columns="market_code", values="cm2_eur").fillna(0)


# ─── SYNTHETIC CONTROL ────────────────────────────────────────────────────────
def run_synthetic_control(pivot: pd.DataFrame, treat: str = "NO",
                           donors: list[str] = None,
                           pre_weeks_end: int = 8) -> None:
    if donors is None:
        donors = [c for c in pivot.columns if c != treat]

    pre = pivot[pivot.index <= pre_weeks_end]
    X_pre = pre[donors].values
    y_pre = pre[treat].values

    res = minimize(
        fun=lambda w: np.sum((y_pre - X_pre @ w) ** 2),
        x0=[1.0 / len(donors)] * len(donors),
        bounds=[(0, 2)] * len(donors),
        method="SLSQP",
    )
    weights = res.x
    pivot["counterfactual"] = pivot[donors].values @ weights
    pivot["icm2_lift"] = pivot[treat] - pivot["counterfactual"]

    post = pivot[pivot.index > pre_weeks_end]
    total_icm2 = post["icm2_lift"].sum()
    spend = 22_000.0
    ipoas = total_icm2 / spend

    pre_rmse = np.sqrt(np.mean((pre[treat].values - (X_pre @ weights)) ** 2))
    pre_mape = np.mean(np.abs((pre[treat].values - X_pre @ weights) / np.maximum(pre[treat].values, 1))) * 100

    print("=== SYNTHETIC CONTROL: NORWAY vs SE/DK/FI ===")
    print(f"Donor Weights: {dict(zip(donors, np.round(weights, 3)))}")
    print(f"Pre-Period RMSE: €{pre_rmse:,.0f}  |  MAPE: {pre_mape:.1f}%  {'(GOOD FIT)' if pre_mape < 5 else '(POOR FIT)'}")
    print(f"4-Week Incremental CM2: €{total_icm2:,.2f}")
    print(f"Incremental Spend:      €{spend:,.2f}")
    print(f"iPOAS:                  {ipoas:.2f}x")
    print(f"Net iCM3:               +€{total_icm2 - spend:,.2f}\n")

    return weights, donors


# ─── IN-SPACE PERMUTATION TEST ────────────────────────────────────────────────
def permutation_test(pivot: pd.DataFrame, treat: str = "NO",
                      donors: list[str] = None, pre_weeks_end: int = 8) -> None:
    if donors is None:
        donors = [c for c in pivot.columns if c not in (treat, "counterfactual", "icm2_lift")]

    all_units = [treat] + donors
    lift_by_unit = {}

    for target in all_units:
        other_donors = [u for u in all_units if u != target]
        pre = pivot[pivot.index <= pre_weeks_end]
        X_pre = pre[other_donors].values
        y_pre = pre[target].values

        res = minimize(
            fun=lambda w: np.sum((y_pre - X_pre @ w) ** 2),
            x0=[1.0 / len(other_donors)] * len(other_donors),
            bounds=[(0, 2)] * len(other_donors),
        )
        post = pivot[pivot.index > pre_weeks_end]
        post_actual = post[target].values
        post_synth  = post[other_donors].values @ res.x
        lift_by_unit[target] = np.sum(post_actual - post_synth)

    actual_lift = lift_by_unit[treat]
    placebo_lifts = [v for k, v in lift_by_unit.items() if k != treat]
    empirical_p = (1 + sum(abs(x) >= abs(actual_lift) for x in placebo_lifts)) / len(all_units)

    print("=== IN-SPACE PERMUTATION TEST (Non-Parametric p-value) ===")
    for unit, lift in sorted(lift_by_unit.items(), key=lambda x: x[1], reverse=True):
        tag = " <-- ACTUAL TREATED" if unit == treat else " (Placebo)"
        print(f"  {unit}: €{lift:+10,.2f}{tag}")
    print(f"\nEmpirical p-value: {empirical_p:.4f}  {'PASS (Statistically significant)' if empirical_p < 0.10 else 'WARN (Borderline)'}\n")


def main():
    if not DB_PATH.exists():
        print(f"DuckDB not found at {DB_PATH}. Run 'make run' first.")
        sys.exit(1)

    db    = duckdb.connect(str(DB_PATH), read_only=True)
    df    = load_nordic_panel(db)
    db.close()

    if df.empty or df["market_code"].nunique() < 2:
        print("Insufficient Nordic panel data. Falling back to mock data.")
        # Mock data matching the spec
        weeks = np.arange(1, 13)
        pivot = pd.DataFrame({
            "SE": [48000, 50000, 52000, 51000, 54000, 56000, 58000, 60000, 62000, 63000, 65000, 66000],
            "DK": [21000, 22000, 21500, 23000, 24000, 24500, 25000, 26000, 26500, 27000, 27500, 28000],
            "FI": [14000, 14500, 15000, 14800, 15500, 16000, 16200, 16800, 17000, 17200, 17500, 17800],
        }, index=weeks)
        pivot["NO"] = (0.7 * pivot["SE"] + 0.5 * pivot["DK"]) + \
                      [0, 300, -200, 150, -100, 250, -150, 100, 13500, 14800, 15200, 14100]
    else:
        pivot = build_weekly_pivot(df)

    if "NO" not in pivot.columns:
        print("Norway (NO) not in panel. Check geo experiment seeds.")
        sys.exit(1)

    donors = [c for c in ["SE", "DK", "FI"] if c in pivot.columns]
    run_synthetic_control(pivot, treat="NO", donors=donors)
    permutation_test(pivot, treat="NO", donors=donors)


if __name__ == "__main__":
    main()
