-- Q1. Installed machines by category
SELECT category,
       COUNT(*) AS machines
FROM analytics.dim_equipment
GROUP BY category
ORDER BY machines DESC;

-- Q2. Failures per machine, by model
-- Failure = a completed corrective work order (see kpi_dictionary.md)
SELECT e.model_name,
       COUNT(DISTINCT e.equipment_id) AS machines,
       COUNT(w.work_order_id)         AS failures,
       ROUND(COUNT(w.work_order_id)::numeric
             / COUNT(DISTINCT e.equipment_id), 2) AS failures_per_machine
FROM analytics.dim_equipment e
LEFT JOIN analytics.fact_work_order w
       ON w.equipment_id = e.equipment_id
      AND w.maintenance_type = 'Corrective'
      AND w.status = 'Completed'
GROUP BY e.model_name
ORDER BY failures_per_machine DESC;

-- Q3. Service requests by priority: total, open, resolved
SELECT priority,
       COUNT(*)                                       AS total_requests,
       COUNT(*) FILTER (WHERE status = 'Open')        AS open_requests,
       COUNT(*) FILTER (WHERE status = 'Resolved')    AS resolved_requests
FROM analytics.fact_service_request
GROUP BY priority
ORDER BY CASE priority WHEN 'Critical' THEN 1 WHEN 'High' THEN 2
                       WHEN 'Medium' THEN 3 ELSE 4 END;


-- Q4. Downtime hours by equipment category (corrective jobs only)
SELECT e.category,
       COUNT(*)                          AS failures,
       ROUND(SUM(w.downtime_hours), 1)   AS total_downtime_hours,
       ROUND(AVG(w.downtime_hours), 2)   AS avg_downtime_per_failure
FROM analytics.fact_work_order w
JOIN analytics.dim_equipment e ON e.equipment_id = w.equipment_id
WHERE w.maintenance_type = 'Corrective'
  AND w.status = 'Completed'
GROUP BY e.category
ORDER BY total_downtime_hours DESC;

-- Q5. Maintenance cost by type, split into labour and parts
SELECT w.maintenance_type,
       COUNT(*)                                          AS jobs,
       ROUND(SUM(w.labour_cost), 2)                      AS labour_cost,
       ROUND(SUM(COALESCE(p.parts_cost, 0)), 2)          AS parts_cost,
       ROUND(SUM(w.labour_cost + COALESCE(p.parts_cost, 0)), 2) AS total_cost,
       ROUND(AVG(w.labour_cost + COALESCE(p.parts_cost, 0)), 2) AS avg_cost_per_job
FROM analytics.fact_work_order w
LEFT JOIN (
    SELECT work_order_id, SUM(line_cost) AS parts_cost
    FROM analytics.fact_part_usage
    GROUP BY work_order_id
) p ON p.work_order_id = w.work_order_id
WHERE w.status = 'Completed'
GROUP BY w.maintenance_type
ORDER BY total_cost DESC;

-- Q6. Total maintenance cost per month (date basis: completion date)
SELECT TO_CHAR(w.completed_at, 'YYYY-MM')                AS month,
       COUNT(*)                                          AS jobs,
       ROUND(SUM(w.labour_cost + COALESCE(p.parts_cost, 0)), 2) AS total_cost
FROM analytics.fact_work_order w
LEFT JOIN (
    SELECT work_order_id, SUM(line_cost) AS parts_cost
    FROM analytics.fact_part_usage
    GROUP BY work_order_id
) p ON p.work_order_id = w.work_order_id
WHERE w.status = 'Completed'
GROUP BY TO_CHAR(w.completed_at, 'YYYY-MM')
ORDER BY month;

-- Q7. SLA compliance % by region (resolved requests only)
SELECT s.region,
       COUNT(*) AS resolved_requests,
       COUNT(*) FILTER (
           WHERE EXTRACT(EPOCH FROM (r.resolved_at - r.created_at)) / 3600
                 <= r.sla_resolve_target_hours
       ) AS met_sla,
       ROUND(100.0 * COUNT(*) FILTER (
           WHERE EXTRACT(EPOCH FROM (r.resolved_at - r.created_at)) / 3600
                 <= r.sla_resolve_target_hours
       ) / COUNT(*), 1) AS sla_compliance_pct,
       ROUND(AVG(EXTRACT(EPOCH FROM (r.resolved_at - r.created_at)) / 3600), 1) AS avg_resolution_hours
FROM analytics.fact_service_request r
JOIN analytics.dim_customer_site s ON s.site_id = r.site_id
WHERE r.status = 'Resolved'
GROUP BY s.region
ORDER BY sla_compliance_pct;

-- Q8. Supplier delivery performance: the 10 weakest by on-time % (delivered orders only)
SELECT sp.supplier_id,
       sp.supplier_name,
       COUNT(*) AS delivered_orders,
       ROUND(100.0 * COUNT(*) FILTER (
           WHERE po.actual_delivery_date <= po.promised_delivery_date
       ) / COUNT(*), 1) AS on_time_pct,
       ROUND(AVG(po.actual_delivery_date - po.order_date), 1) AS avg_lead_time_days
FROM analytics.fact_purchase_order po
JOIN analytics.dim_supplier sp ON sp.supplier_id = po.supplier_id
WHERE po.status = 'Delivered'
GROUP BY sp.supplier_id, sp.supplier_name
ORDER BY on_time_pct ASC
LIMIT 10;