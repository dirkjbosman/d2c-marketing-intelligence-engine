# End-to-End Pipeline Architecture

```mermaid
flowchart TD
    subgraph RAW["Stage 1 — Raw Inputs (seeds/)"]
        A1["Shopify Orders<br/>10k+ orders, 20 markets"]
        A2["GA4 Browser Events<br/>25% DE loss injected"]
        A3["sGTM Server Webhook<br/>event_id mismatches"]
        A4["Ad Spend Daily<br/>8 channels x 20 markets"]
        A5["ERP Inventory<br/>SKU stock + lead times"]
        A6["CRM Holdout<br/>90/10 experiment split"]
    end

    subgraph STAGE3["Stage 2 — dbt Transformations"]
        B1["Staging Models<br/>11 models: stg_shopify, stg_ga4, stg_sgtm"]
        B2["QA Gate: audit_tracking_integrity<br/>GDPR flag blocks deploy<br/>Event-ID dedup + EMQ score"]
        B3["Core Economics<br/>mart_daily_marketing_economics<br/>MER, POAS, CM3, nCAC ex-VAT"]
        B4["Experiment Models<br/>exp_geo_incrementality_panel<br/>exp_crm_holdout_users"]
        B5["Growth Models<br/>Funnel, Creative, Traffic Quality"]
        B6["Governance<br/>rpt_metric_reality_check<br/>rpt_inventory_media_guardrail"]
    end

    subgraph STAGE4["Stage 3 — Python Causal Models"]
        C1["01 Geo-Lift DiD<br/>In-Time Placebo + MDE Power Sim"]
        C2["02 Synthetic Control<br/>NO vs SE/DK/FI + Permutation Test"]
        C3["03 CausalML X-Learner<br/>CRM Uplift: Persuadables vs Sure Things"]
        C4["04 Adstock + Hill<br/>mPOAS Budget Allocator, 250k/week"]
    end

    subgraph STAGE5["Stage 4 — dbt Charts + Semantic Layer"]
        D1["MetricFlow Metrics<br/>MER, POAS, nCAC, CM3"]
        D2["Saved Queries<br/>5 pre-built MetricFlow queries"]
        D3["dbt Charts YAML<br/>15 charts, 6 tabs<br/>Glossary + Recommendations"]
        D4["dct serve<br/>localhost:8081"]
    end

    subgraph STAGE6["Stage 5 — MCP Governance"]
        E1["MCP Server Manifest<br/>Read-only, 512MB ceiling<br/>Country RBAC, PII Blocklist"]
        E2["Known-Answer Evals<br/>7 evals: vanity ROAS guard<br/>GDPR refusal, tracking gate"]
        E3["MCP Query Simulator<br/>CLI demo of tool routing<br/>Evidence footer, PII block"]
    end

    A1 --> B1
    A2 --> B1
    A3 --> B1
    A4 --> B1
    A5 --> B1
    A6 --> B1
    B1 --> B2
    B2 -->|"gdpr_violation_flag = false"| B3
    B3 --> B4
    B3 --> B5
    B3 --> B6
    B3 --> C1
    B3 --> C2
    B3 --> C3
    B3 --> C4
    B3 --> D1
    D1 --> D2
    D2 --> D3
    D3 --> D4
    C1 --> D3
    C2 --> D3
    C3 --> D3
    C4 --> D3
    B6 --> E1
    E1 --> E2
    E2 --> E3

    style B2 fill:#ff6b6b,color:#fff
    style E2 fill:#ffa94d,color:#fff
    style D4 fill:#51cf66,color:#fff
```
