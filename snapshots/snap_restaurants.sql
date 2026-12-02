{% snapshot snap_restaurants %}

{{
    config(
        target_schema=target.schema,
        unique_key='restaurant_id',
        strategy='check',
        check_cols=['commission_rate']
    )
}}

-- fp_restaurants has no updated_at column, so the timestamp strategy can't work here.
-- check compares commission_rate on every run and opens a new version when it changes.
-- only the id and the tracked column are captured. the type 1 columns come from staging.
-- it reads the raw table, as dbt recommends, so it records what the source actually said.
select
    restaurant_id,
    commission_rate
from {{ source('final_project', 'fp_restaurants') }}

{% endsnapshot %}