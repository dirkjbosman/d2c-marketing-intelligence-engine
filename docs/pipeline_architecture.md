# End-to-End Pipeline Architecture

```mermaid
flowchart TD
    A["Seeds\n14 markets · 8 channels\nShopify · GA4 · sGTM · ERP · CRM"] --> B
    B["dbt Staging\n11 models"] --> C
    C["QA Gate\naudit_tracking_integrity\nGDPR flag blocks deploy"] --> D
    D["dbt Marts\nPOAS · CM3 · MER · nCAC"] --> E
    D --> F
    D --> G
    E["Python Causal Models\nGeo-Lift DiD · Synth Control\nX-Learner · Budget Allocator"] --> F
    F["dbt Charts\n6 tabs · 15 charts\nFormulas + Recommendations"]
    G["MCP Governance\nRead-only · RBAC · PII block\n7 known-answer evals"] --> F
```
