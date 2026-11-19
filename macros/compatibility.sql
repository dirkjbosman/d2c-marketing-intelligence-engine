-- Cross-database compatibility macros
-- Production BigQuery: use native functions. Local DuckDB: these shims keep SQL identical.

{% macro safe_divide(numerator, denominator) %}
    ({{ numerator }}) * 1.0 / NULLIF({{ denominator }}, 0)
{% endmacro %}

{% macro countif(condition) %}
    COUNT(*) FILTER (WHERE {{ condition }})
{% endmacro %}

{% macro timestamp_diff_seconds(ts_end, ts_start) %}
    EPOCH({{ ts_end }}) - EPOCH({{ ts_start }})
{% endmacro %}

{% macro date_sub_days(date_expr, n_days) %}
    {{ date_expr }} - INTERVAL '{{ n_days }}' DAY
{% endmacro %}

{% macro from_epoch_ms(epoch_col) %}
    epoch_ms({{ epoch_col }})
{% endmacro %}
