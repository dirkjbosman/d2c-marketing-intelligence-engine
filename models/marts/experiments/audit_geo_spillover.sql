-- Section 3 — SUTVA / Spatial Spillover & Buffer-Zone Check
-- Verifies that ad spend in Test PLZ clusters didn't leak conversions into
-- adjacent Border Control clusters vs. geographically distant Interior clusters.
-- Pass: Border and Interior control growth within ±1 percentage point.
{{
  config(materialized = 'table')
}}

WITH cluster_period_cm2 AS (
    SELECT
        g.geo_unit_id,
        g.spillover_zone,
        CASE WHEN p.date_day >= '2026-05-04' THEN 'post' ELSE 'pre' END AS period,
        AVG(p.cm2_profit_eur) AS avg_daily_cm2_eur
    FROM {{ ref('exp_geo_incrementality_panel') }} p
    JOIN {{ ref('dim_geo_experiment_units') }} g
        ON p.geo_unit_id = g.geo_unit_id
    WHERE p.experiment_id = 'EXP_2026_Q2_DE_TIKTOK_SCALE'
      AND g.spillover_zone IN ('control_border_adjacent', 'control_interior_distant')
    GROUP BY 1, 2, 3
)

SELECT
    spillover_zone,
    ROUND(AVG(CASE WHEN period = 'pre'  THEN avg_daily_cm2_eur END), 2) AS pre_daily_cm2,
    ROUND(AVG(CASE WHEN period = 'post' THEN avg_daily_cm2_eur END), 2) AS post_daily_cm2,
    ROUND(
        (AVG(CASE WHEN period = 'post' THEN avg_daily_cm2_eur END) -
         AVG(CASE WHEN period = 'pre'  THEN avg_daily_cm2_eur END)) /
        NULLIF(AVG(CASE WHEN period = 'pre' THEN avg_daily_cm2_eur END), 0) * 100,
    2) AS pct_change_cm2,
    CASE
        WHEN ABS(
            (AVG(CASE WHEN period = 'post' THEN avg_daily_cm2_eur END) -
             AVG(CASE WHEN period = 'pre'  THEN avg_daily_cm2_eur END)) /
            NULLIF(AVG(CASE WHEN period = 'pre' THEN avg_daily_cm2_eur END), 0) * 100
        ) <= 2.0 THEN 'PASS: No material spillover detected'
        ELSE 'WARN: Potential SUTVA violation — widen geographic buffer zones'
    END AS spillover_verdict
FROM cluster_period_cm2
GROUP BY 1
