-- one row per menu item (214 rows). item 51 stays even though nobody ordered it.
select
    item_id,
    restaurant_id,
    item_name,
    item_category,
    cast(base_price as numeric) as list_price
from {{ source('final_project', 'fp_menu_items') }}