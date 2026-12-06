# Database Schema (Planning)

All enterprise data is SYNTHETIC (made up). Company: AeroTech Industrial Systems (fictional).

## Dimension tables
| Table | Grain (one row = ...) |
|---|---|
| dim_customer_site | one customer site |
| dim_equipment | one machine |
| dim_technician | one technician |
| dim_spare_part | one spare part type |
| dim_supplier | one supplier |
| dim_date | one calendar day |

## Fact tables
| Table | Grain (one row = ...) |
|---|---|
| fact_service_request | one customer service request |
| fact_work_order | one maintenance job on one machine |
| fact_part_usage | one part type used on one work order |
| fact_purchase_order | one purchase order for one part from one supplier |

## Rule to avoid double counting
Aggregate fact_part_usage to work-order level BEFORE joining it to labour cost.