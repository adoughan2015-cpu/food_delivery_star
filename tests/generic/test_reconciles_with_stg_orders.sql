{% test reconciles_with_stg_orders(model, column_name) %}

-- fails when the fact total drifts from the source total for real lines (quantity not 99).
with fact_total as (
    select sum({{ column_name }}) as amount
    from {{ model }}
),

source_total as (
    select sum(line_total) as amount
    from {{ ref('stg_orders') }}
    where quantity != 99
)

select
    fact_total.amount as fact_amount,
    source_total.amount as source_amount
from fact_total
cross join source_total
where abs(fact_total.amount - source_total.amount) > 0.01

{% endtest %}