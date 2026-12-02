# food_delivery_star

Milestone 3 dbt project. It turns the five raw tables in the BigQuery dataset
`final_project` into a star schema with two fact tables (fct_order_lines, fct_orders)
and five dimensions.

Run in this order. dim_restaurant reads the snapshot, so the snapshot goes first:

    dbt snapshot
    dbt run
    dbt test

Layers: staging (views, one per source table) -> intermediate (views) -> marts (tables).