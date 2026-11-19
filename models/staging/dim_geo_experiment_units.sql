-- Dimension: Geo experiment treatment/control assignments
SELECT
    experiment_id,
    geo_unit_id,
    market_code,
    unit_role,  -- 'treatment' | 'control_donor'
    postal_prefix_2d,
    spillover_zone
FROM {{ ref('raw_geo_experiment_units') }}
