.PHONY: help setup generate seed run test docs demo causal mcp evals run-all validate-metrics clean

PYTHON := .venv/bin/python
DBT    := .venv/bin/dbt
PIP    := .venv/bin/pip

# ── Help ───────────────────────────────────────────────────────────────────────
# Default target: show the end-to-end workflow
help:
	@echo ""
	@echo "D2C Marketing Intelligence Engine — End-to-End Workflow"
	@echo "========================================================"
	@echo ""
	@echo "STAGE 1 — Setup"
	@echo "  make setup          Install Python deps (dbt-duckdb, scipy, causalml...)"
	@echo ""
	@echo "STAGE 2 — Generate synthetic data"
	@echo "  make generate       Seed 10 CSV files with intentional data stories"
	@echo "                      (tracking loss, Norway POAS, Klarna drop, GDPR flag...)"
	@echo ""
	@echo "STAGE 3 — dbt pipeline (SQL transformations)"
	@echo "  make seed           Load CSVs into DuckDB"
	@echo "  make run            Build all 40+ staging + QA + mart models"
	@echo "  make test           Run data quality gates (GDPR enforcement, event_id dedup)"
	@echo ""
	@echo "STAGE 4 — Python causal models & budget optimizer"
	@echo "  make causal         Run all 4 Python models:"
	@echo "                      01 Geo-Lift DiD + placebo + permutation test"
	@echo "                      02 Cross-country synthetic control (NO vs SE/DK/FI)"
	@echo "                      03 CausalML X-Learner CRM uplift targeting"
	@echo "                      04 Adstock + Hill mPOAS budget allocator"
	@echo ""
	@echo "STAGE 5 — Charts & exploration"
	@echo "  make demo           dbt docs generate + serve (DAG + Semantic Layer + Charts)"
	@echo "                      Opens http://localhost:8080"
	@echo ""
	@echo "STAGE 6 — MCP governance & AI eval suite"
	@echo "  make mcp            Interactive MCP query simulator (Country Manager prompts)"
	@echo "  make evals          Run all 7 known-answer evals (CI governance validation)"
	@echo ""
	@echo "SHORTCUTS"
	@echo "  make run-all        Run stages 2–4 in sequence (data → dbt → causal)"
	@echo "  make validate-metrics  Validate MetricFlow semantic layer definitions"
	@echo "  make clean          Remove build artefacts (keep source files)"
	@echo ""

# ── Stage 1: Environment ───────────────────────────────────────────────────────
setup:
	$(PIP) install -e ".[dev]"
	@echo ""
	@echo "✓ Setup complete. Run 'make run-all' to execute the full pipeline."

# ── Stage 2: Synthetic data generation ────────────────────────────────────────
generate:
	@echo "Generating mock seed data with intentional business stories..."
	$(PYTHON) data_generator/generate_mock_warehouse.py
	@echo "✓ Seeds written to seeds/*.csv"

# ── Stage 3: dbt pipeline ──────────────────────────────────────────────────────
seed:
	@echo "Loading seed CSVs into DuckDB..."
	$(DBT) seed --profiles-dir .

run:
	@echo "Building all dbt models (staging → QA → marts)..."
	$(DBT) run --profiles-dir .

test:
	@echo "Running data quality gates (GDPR, event_id dedup, tracking health)..."
	$(DBT) test --profiles-dir .

# ── Stage 4: Python causal models ─────────────────────────────────────────────
causal:
	@echo "──────────────────────────────────────────────────────────────"
	@echo "01 Geo-Lift DiD + In-Time Placebo + MDE Power Sim (Section 3)"
	@echo "──────────────────────────────────────────────────────────────"
	$(PYTHON) python_models/01_geolift_and_backtest.py
	@echo ""
	@echo "──────────────────────────────────────────────────────────────"
	@echo "02 Cross-Country Synthetic Control: NO vs SE/DK/FI (Section 3)"
	@echo "──────────────────────────────────────────────────────────────"
	$(PYTHON) python_models/02_cross_country_synth_control.py
	@echo ""
	@echo "──────────────────────────────────────────────────────────────"
	@echo "03 CausalML X-Learner: CRM Voucher Uplift Targeting (Section 3)"
	@echo "──────────────────────────────────────────────────────────────"
	$(PYTHON) python_models/03_causalml_crm_uplift.py
	@echo ""
	@echo "──────────────────────────────────────────────────────────────"
	@echo "04 Adstock + Hill mPOAS Budget Allocator (Section 4)"
	@echo "──────────────────────────────────────────────────────────────"
	$(PYTHON) python_models/04_adstock_hill_budget_allocator.py

# ── Stage 5: dbt Charts / docs explorer ───────────────────────────────────────
docs:
	$(DBT) docs generate --profiles-dir . && $(DBT) docs serve --profiles-dir .

demo: docs

# ── Stage 6: MCP governance ───────────────────────────────────────────────────
mcp:
	@echo "Starting MCP Query Simulator (interactive). Type 'quit' to exit."
	$(PYTHON) python_models/05_mcp_query_simulator.py

evals:
	@echo "Running known-answer eval suite (7 governance evals)..."
	$(PYTHON) python_models/05_mcp_query_simulator.py --eval

# ── Semantic Layer validation ──────────────────────────────────────────────────
validate-metrics:
	$(DBT) sl validate --profiles-dir .

# ── Full pipeline (stages 2–4) ─────────────────────────────────────────────────
run-all: generate seed run test causal
	@echo ""
	@echo "════════════════════════════════════════════════════════════════"
	@echo "✓ Full pipeline complete."
	@echo ""
	@echo "  Next steps:"
	@echo "    make demo   → Open dbt Charts + Semantic Layer explorer"
	@echo "    make mcp    → Run MCP query simulator"
	@echo "    make evals  → Validate AI governance (7 known-answer evals)"
	@echo "════════════════════════════════════════════════════════════════"

# ── Cleanup ────────────────────────────────────────────────────────────────────
clean:
	rm -rf target/ dbt_packages/ logs/
	find seeds/ -name "*.csv" ! -name ".gitkeep" -delete
	find assets/ -name "*.png" -delete
	@echo "✓ Cleaned build artefacts. Re-run 'make run-all' to rebuild."
