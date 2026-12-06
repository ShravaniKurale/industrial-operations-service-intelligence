-- An index works like the index at the back of a book:
-- the database jumps straight to the right rows instead of reading every row.
-- We add them on the columns we join and filter by most.

CREATE INDEX idx_equipment_site       ON analytics.dim_equipment (site_id);
CREATE INDEX idx_equipment_model      ON analytics.dim_equipment (model_name);

CREATE INDEX idx_request_equipment    ON analytics.fact_service_request (equipment_id);
CREATE INDEX idx_request_site         ON analytics.fact_service_request (site_id);
CREATE INDEX idx_request_technician   ON analytics.fact_service_request (technician_id);
CREATE INDEX idx_request_created      ON analytics.fact_service_request (created_at);

CREATE INDEX idx_wo_equipment         ON analytics.fact_work_order (equipment_id);
CREATE INDEX idx_wo_technician        ON analytics.fact_work_order (technician_id);
CREATE INDEX idx_wo_completed         ON analytics.fact_work_order (completed_at);

CREATE INDEX idx_usage_part           ON analytics.fact_part_usage (part_id);

CREATE INDEX idx_po_supplier          ON analytics.fact_purchase_order (supplier_id);
CREATE INDEX idx_po_part              ON analytics.fact_purchase_order (part_id);
CREATE INDEX idx_po_order_date        ON analytics.fact_purchase_order (order_date);