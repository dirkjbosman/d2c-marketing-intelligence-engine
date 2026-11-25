"""
Control Tower — dbt Charts Entry Point
======================================
This project uses dbt's native Semantic Layer + MetricFlow + dbt Charts YAML
(charts/control_tower_charts.yml) as the BI layer. No external dashboard tool needed.

HOW TO LAUNCH
─────────────
  make demo
  # → runs: dbt docs generate && dbt docs serve --profiles-dir .
  # → opens: http://localhost:8080  (DAG lineage + metric explorer + chart definitions)

WHAT RENDERS
────────────
  dbt docs serve exposes:
  • Full DAG lineage across all 40+ models
  • Semantic Layer: MER, POAS, nCAC, Day-0 Payback, CM3 metric definitions
  • Saved Queries (5 pre-built MetricFlow queries) — query locally with:
      dbt sl query --metrics poas --group-by market_code --profiles-dir .
  • Exposures: exec_14_market_cm3_control_tower links all chart dependencies
  • Chart YAML definitions: charts/control_tower_charts.yml (12 charts, 6 tabs)

CHART DEFINITIONS (charts/control_tower_charts.yml)
────────────────────────────────────────────────────
  Tab 1 — Executive POAS:
    • poas_heatmap_20_markets       — 20-market POAS heatmap (break-even = 1.0x)
    • cm3_weekly_waterfall          — Weekly CM3 profit by product category
    • mer_trend_all_markets         — Rolling MER trend with target reference lines

  Tab 2 — Channel Reality Check:
    • channel_roas_reality_check    — Platform ROAS vs Realized POAS vs Causal iPOAS
    • budget_vs_mpoas_scatter       — Spend vs marginal POAS: scale vs cut quadrant

  Tab 3 — Funnel Analysis:
    • configurator_funnel_by_market — 5-step funnel: PDP → Config → Checkout → Pay → Buy
    • market_poas_vs_ncac_quadrant  — Market portfolio: POAS × nCAC positioning

  Tab 4 — Creative Performance:
    • creative_cm3_by_angle         — CM3 per creative angle heatmap + fatigue flags
    • thumbstop_vs_cm3_scatter      — Thumbstop rate vs CM3 efficiency scatter

  Tab 5 — Tracking Health:
    • tracking_capture_rate_trend   — Daily capture rate vs 92% SLA threshold
    • connector_sla_status          — 9-connector freshness SLA status grid

  Tab 6 — Anomaly Alerts:
    • daily_anomaly_alerts_table    — Z-score anomalies with root-cause diagnosis

PRODUCTION RENDERING
────────────────────
  In dbt Cloud, these chart YAML definitions render natively in the Explorer UI.
  The same charts deploy to BigQuery (production) or DuckDB (local dev) unchanged —
  dbt's adapter abstraction handles the SQL dialect difference.

SEMANTIC LAYER QUERIES (local CLI)
───────────────────────────────────
  # POAS by market, last 14 days
  dbt sl query \\
    --metrics poas,cm3_total,mer \\
    --group-by market_code,date_day__day \\
    --where "date_day >= dateadd('day', -14, current_date)" \\
    --profiles-dir .

  # nCAC trend by channel
  dbt sl query \\
    --metrics ncac,day_0_payback_ratio \\
    --group-by channel,market_code,date_day__week \\
    --profiles-dir .

MCP AGENT INTEGRATION
─────────────────────
  The MCP server (mcp_governance/d2c_shopify_marketing_mcp_manifest.yaml) routes
  natural-language queries through the same saved_queries defined in
  semantic_marketing.yml. Chart data is the same as MCP agent data — single
  source of truth.

  Example agent query → chart query mapping:
    "What was our POAS in Germany last week?" → sq_poas_by_market_14d
    "Which channels are over-reporting ROAS?" → channel_roas_reality_check chart
    "Should we cut Meta Prospecting?"         → sq_channel_poas_waterfall + causal priors
"""

# This file is intentionally a documentation stub.
# All visualisation is handled by dbt Charts (charts/control_tower_charts.yml)
# and the dbt Semantic Layer (models/marts/core_economics/semantic_marketing.yml).
#
# Run: make demo
