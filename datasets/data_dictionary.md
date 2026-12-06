# Data Dictionary

All enterprise data is SYNTHETIC. Company: AeroTech Industrial Systems (fictional).
Column names below are final. Any change must be updated everywhere.

## dim_customer_site (one row = one customer site)
| Column | Type | Meaning and purpose |
|---|---|---|
| site_id (PK) | VARCHAR | Unique site ID, e.g. SITE001 |
| site_name | VARCHAR | Name of the site |
| country | VARCHAR | Country, used for the country slicer |
| region | VARCHAR | Sales region (Asia-Pacific, Europe, Americas, Middle East & Africa), used to compare regions |
| city | VARCHAR | City of the site |
| industry_sector | VARCHAR | Customer's industry, e.g. Food, Pharma, Automotive |

## dim_equipment (one row = one machine)
| Column | Type | Meaning and purpose |
|---|---|---|
| equipment_id (PK) | VARCHAR | Unique machine ID, e.g. EQ0001 |
| site_id (FK) | VARCHAR | Where the machine is installed |
| model_name | VARCHAR | Product model, used to find failure-prone models |
| category | VARCHAR | Air Compressor, Pump, Motor, Generator or Vacuum System |
| installation_date | DATE | Day it was installed; used to calculate age |
| warranty_end_date | DATE | Last day of warranty; always after installation_date |

## dim_technician (one row = one technician)
| Column | Type | Meaning and purpose |
|---|---|---|
| technician_id (PK) | VARCHAR | Unique technician ID, e.g. TECH001 |
| technician_name | VARCHAR | Fictional name |
| region | VARCHAR | Region the technician works in |
| skill_level | VARCHAR | Junior, Mid or Senior |
| hourly_rate | NUMERIC | Labour cost per hour; used to calculate labour_cost |

## dim_spare_part (one row = one part type)
| Column | Type | Meaning and purpose |
|---|---|---|
| part_id (PK) | VARCHAR | Unique part ID, e.g. PART001 |
| part_name | VARCHAR | Name of the part, e.g. Air Filter |
| part_category | VARCHAR | Group of the part, e.g. Filters, Seals, Bearings |
| standard_unit_cost | NUMERIC | Normal price of one unit |

## dim_supplier (one row = one supplier)
| Column | Type | Meaning and purpose |
|---|---|---|
| supplier_id (PK) | VARCHAR | Unique supplier ID, e.g. SUP001 |
| supplier_name | VARCHAR | Fictional company name |
| country | VARCHAR | Where the supplier is based |

## dim_date (one row = one calendar day)
| Column | Type | Meaning and purpose |
|---|---|---|
| date_key (PK) | DATE | The day itself |
| year | INTEGER | Year, for the year slicer |
| quarter | INTEGER | 1 to 4 |
| month_number | INTEGER | 1 to 12 |
| month_name | VARCHAR | January, February, ... |
| month_key | VARCHAR | Year and month like 2025-03; links AI summaries to the month slicer |
| day_of_week | VARCHAR | Monday, Tuesday, ... |
| is_weekend | BOOLEAN | True for Saturday and Sunday |

## fact_service_request (one row = one customer service request)
| Column | Type | Meaning and purpose |
|---|---|---|
| request_id (PK) | VARCHAR | Unique request ID, e.g. REQ00001 |
| equipment_id (FK) | VARCHAR | Machine with the problem |
| site_id (FK) | VARCHAR | Site that raised the request |
| technician_id (FK) | VARCHAR | Technician assigned |
| priority | VARCHAR | Critical, High, Medium or Low |
| status | VARCHAR | Open or Resolved |
| created_at | TIMESTAMP | When the request was raised |
| first_response_at | TIMESTAMP | When we first replied; empty if no reply yet |
| resolved_at | TIMESTAMP | When it was resolved; empty if still open |
| sla_response_target_hours | INTEGER | Promised reply time from the SLA policy |
| sla_resolve_target_hours | INTEGER | Promised fix time from the SLA policy |

## fact_work_order (one row = one maintenance job on one machine)
| Column | Type | Meaning and purpose |
|---|---|---|
| work_order_id (PK) | VARCHAR | Unique job ID, e.g. WO00001 |
| request_id (FK) | VARCHAR | Linked service request; empty for planned preventive jobs |
| equipment_id (FK) | VARCHAR | Machine worked on |
| technician_id (FK) | VARCHAR | Technician who did the job |
| maintenance_type | VARCHAR | Preventive (planned) or Corrective (a repair after a failure) |
| status | VARCHAR | Completed or In Progress |
| machine_stopped_at | TIMESTAMP | When the machine stopped; empty for preventive jobs |
| repair_started_at | TIMESTAMP | When hands-on work began |
| completed_at | TIMESTAMP | When the job finished; never before repair_started_at |
| downtime_hours | NUMERIC | Hours from machine_stopped_at to completed_at (corrective only) |
| active_repair_hours | NUMERIC | Hours from repair_started_at to completed_at; used for MTTR and labour |
| labour_cost | NUMERIC | active_repair_hours x technician hourly_rate |

## fact_part_usage (one row = one part type used on one work order)
| Column | Type | Meaning and purpose |
|---|---|---|
| part_usage_id (PK) | VARCHAR | Unique ID for the row |
| work_order_id (FK) | VARCHAR | The job that used the part |
| part_id (FK) | VARCHAR | The part used |
| quantity_used | INTEGER | How many units |
| unit_cost_at_use | NUMERIC | Price per unit when used |
| line_cost | NUMERIC | quantity_used x unit_cost_at_use |

## fact_purchase_order (one row = one order for one part from one supplier)
| Column | Type | Meaning and purpose |
|---|---|---|
| purchase_order_id (PK) | VARCHAR | Unique order ID, e.g. PO00001 |
| supplier_id (FK) | VARCHAR | Supplier we ordered from |
| part_id (FK) | VARCHAR | Part ordered |
| order_date | DATE | Day the order was placed |
| promised_delivery_date | DATE | Date the supplier promised |
| actual_delivery_date | DATE | Day it really arrived; empty if not delivered yet |
| quantity_ordered | INTEGER | Units ordered |
| unit_price | NUMERIC | Price per unit |
| order_value | NUMERIC | quantity_ordered x unit_price; used for procurement spend |
| status | VARCHAR | Delivered or Open |

## Separate table (public data, not linked to the tables above)
raw.ai4i_predictive_maintenance: the UCI AI4I 2020 sensor dataset (about 10,000 rows). It is used only for sensor analysis. We do NOT map it onto AeroTech equipment IDs.