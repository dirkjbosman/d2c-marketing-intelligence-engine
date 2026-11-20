"""
Section 3 — CausalML X-Learner: CRM Accessory Voucher Uplift Targeting
=======================================================================
Runs on exp_crm_holdout_users (from DuckDB after `make run`).

Outputs:
  1. Sample Ratio Mismatch (SRM) & Covariate Balance check
  2. Average Treatment Effect (ATE) from 90/10 holdout
  3. X-Learner CATE scores: identifies Persuadables (buy only with voucher)
     vs. Sure Things (buy anyway — discount erodes CM2 margin unnecessarily)

Decision: Only trigger discount voucher email to users with predicted iCM2 > €15.
"""

import sys
from pathlib import Path

import duckdb
import numpy as np
import pandas as pd
from scipy.stats import chisquare

DB_PATH = Path(__file__).parent.parent / "target" / "d2c_shopify.duckdb"
np.random.seed(42)

try:
    from causalml.inference.meta import BaseXRegressor
    from xgboost import XGBRegressor
    CAUSALML_AVAILABLE = True
except ImportError:
    CAUSALML_AVAILABLE = False
    print("WARNING: causalml not installed. Run: pip install causalml xgboost")
    print("         Falling back to ATE-only analysis.\n")


def load_holdout_data(db: duckdb.DuckDBPyConnection) -> pd.DataFrame:
    return db.execute("""
        SELECT customer_id, market_code, crm_experiment_cohort,
               first_product_net_value_eur, days_since_delivery,
               configurator_revisit_count_30d, local_avg_temp_celsius,
               realized_addon_cm2_eur
        FROM main_marts.exp_crm_holdout_users
    """).df()


def srm_check(df: pd.DataFrame) -> None:
    treatment_col = (df["crm_experiment_cohort"] == "treatment_90pct").astype(int)
    obs_treat = int(treatment_col.sum())
    obs_holdout = int((1 - treatment_col).sum())
    n_total = len(df)

    chi2, p_val = chisquare(
        f_obs=[obs_treat, obs_holdout],
        f_exp=[n_total * 0.90, n_total * 0.10],
    )
    verdict = "PASS (Clean randomization)" if p_val > 0.01 else "FAIL — fix assignment logic before training model"
    print("=== 1. SAMPLE RATIO MISMATCH (SRM) CHECK ===")
    print(f"  Observed: {obs_treat} treat ({obs_treat/n_total:.2%}) | {obs_holdout} holdout ({obs_holdout/n_total:.2%})")
    print(f"  Chi-Square p-value: {p_val:.4f}  → {verdict}")

    # Covariate balance (SMD < 0.10)
    print("\n  Covariate Balance (Standardized Mean Difference — must be < 0.10):")
    t_mask = df["crm_experiment_cohort"] == "treatment_90pct"
    for col in ["first_product_net_value_eur", "days_since_delivery", "local_avg_temp_celsius"]:
        t_vals = df.loc[t_mask, col]
        h_vals = df.loc[~t_mask, col]
        pooled_sd = np.sqrt((t_vals.var() + h_vals.var()) / 2)
        smd = abs(t_vals.mean() - h_vals.mean()) / max(pooled_sd, 1e-6)
        flag = "PASS" if smd < 0.10 else "FAIL"
        print(f"    {col:<40s}: SMD = {smd:.4f}  [{flag}]")
    print()


def ate_analysis(df: pd.DataFrame) -> None:
    t_mask = df["crm_experiment_cohort"] == "treatment_90pct"
    ate = df.loc[t_mask, "realized_addon_cm2_eur"].mean() - df.loc[~t_mask, "realized_addon_cm2_eur"].mean()
    t_attach = (df.loc[t_mask, "realized_addon_cm2_eur"] > 0).mean() * 100
    h_attach = (df.loc[~t_mask, "realized_addon_cm2_eur"] > 0).mean() * 100

    print("=== 2. AVERAGE TREATMENT EFFECT (ATE FROM 90/10 HOLDOUT) ===")
    print(f"  Treatment attachment rate: {t_attach:.1f}%  |  Holdout (organic): {h_attach:.1f}%")
    print(f"  Incremental attachment lift: +{t_attach - h_attach:.1f} percentage points")
    print(f"  Average Treatment Effect (ATE): +€{ate:.2f} incremental CM2 / customer")
    print(f"  Klaviyo claimed vs. holdout-proven incremental fraction: {ate / max(df.loc[t_mask, 'realized_addon_cm2_eur'].mean(), 0.01):.1%}\n")


def causalml_cate(df: pd.DataFrame) -> None:
    if not CAUSALML_AVAILABLE:
        print("=== 3. CAUSALML X-LEARNER (skipped — library not installed) ===\n")
        return

    features = ["first_product_net_value_eur", "days_since_delivery",
                "configurator_revisit_count_30d", "local_avg_temp_celsius"]
    treatment = (df["crm_experiment_cohort"] == "treatment_90pct").astype(int)
    outcome = df["realized_addon_cm2_eur"]

    x_learner = BaseXRegressor(
        learner=XGBRegressor(max_depth=3, n_estimators=50, random_state=42, verbosity=0)
    )
    x_learner.fit(X=df[features], treatment=treatment, y=outcome)
    df = df.copy()
    df["predicted_icm2_uplift_eur"] = x_learner.predict(X=df[features])

    persuadables = df[df["predicted_icm2_uplift_eur"] > 15.0]
    sure_things  = df[df["predicted_icm2_uplift_eur"] <= 0]

    print("=== 3. CAUSALML X-LEARNER CATE TARGETING ===")
    print(f"  Persuadables (send voucher):    {len(persuadables)/len(df)*100:.1f}% of base | Avg iCM2: +€{persuadables['predicted_icm2_uplift_eur'].mean():.2f}")
    print(f"  Sure Things (buy anyway):       {len(sure_things)/len(df)*100:.1f}% — withhold discount to protect CM2 margin")
    print(f"  Policy: Only trigger voucher flow for {len(persuadables):,} customers with predicted iCM2 > €15")
    total_lift = persuadables["predicted_icm2_uplift_eur"].sum()
    print(f"  Projected incremental CM2 (targeted):  +€{total_lift:,.0f}\n")


def main():
    if not DB_PATH.exists():
        print(f"DuckDB not found at {DB_PATH}. Run 'make run' first.")
        sys.exit(1)

    db = duckdb.connect(str(DB_PATH), read_only=True)
    df = load_holdout_data(db)
    db.close()

    if df.empty:
        print("No CRM holdout data found. Check seeds and dbt run.")
        sys.exit(1)

    print(f"Loaded {len(df):,} product buyers from holdout experiment.\n")
    srm_check(df)
    ate_analysis(df)
    causalml_cate(df)


if __name__ == "__main__":
    main()
