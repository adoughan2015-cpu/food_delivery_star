{% test one_value_per_order(model, column_name) %}

-- returns every order whose lines carry more than one value in this column.
-- a null counts as a value of its own, so null on one line and 4.5 on another fails.
select order_id
from {{ model }}
group by order_id
having count(distinct coalesce(cast({{ column_name }} as string), 'null')) > 1

{% endtest %}