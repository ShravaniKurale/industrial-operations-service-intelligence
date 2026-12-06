-- AeroTech Industrial Systems (fictional): database creation script
-- All enterprise data is SYNTHETIC.

CREATE SCHEMA raw;
CREATE SCHEMA analytics;

-- ============ DIMENSION TABLES (the lists) ============

CREATE TABLE analytics.dim_date (
    date_key     DATE PRIMARY KEY,
    year         INTEGER     NOT NULL,
    quarter      INTEGER     NOT NULL CHECK (quarter BETWEEN 1 AND 4),
    month_number INTEGER     NOT NULL CHECK (month_number BETWEEN 1 AND 12),
    month_name   VARCHAR(12) NOT NULL,
    month_key    VARCHAR(7)  NOT NULL,
    day_of_week  VARCHAR(10) NOT NULL,
    is_weekend   BOOLEAN     NOT NULL
);

CREATE TABLE analytics.dim_customer_site (
    site_id         VARCHAR(10)  PRIMARY KEY,
    site_name       VARCHAR(100) NOT NULL,
    country         VARCHAR(50)  NOT NULL,
    region          VARCHAR(30)  NOT NULL,
    city            VARCHAR(50)  NOT NULL,
    industry_sector VARCHAR(50)  NOT NULL
);

CREATE TABLE analytics.dim_technician (
    technician_id   VARCHAR(10)  PRIMARY KEY,
    technician_name VARCHAR(100) NOT NULL,
    region          VARCHAR(30)  NOT NULL,
    skill_level     VARCHAR(10)  NOT NULL CHECK (skill_level IN ('Junior','Mid','Senior')),
    hourly_rate     NUMERIC(8,2) NOT NULL CHECK (hourly_rate > 0)
);

CREATE TABLE analytics.dim_spare_part (
    part_id            VARCHAR(10)   PRIMARY KEY,
    part_name          VARCHAR(100)  NOT NULL,
    part_category      VARCHAR(30)   NOT NULL,
    standard_unit_cost NUMERIC(10,2) NOT NULL CHECK (standard_unit_cost > 0)
);

CREATE TABLE analytics.dim_supplier (
    supplier_id   VARCHAR(10)  PRIMARY KEY,
    supplier_name VARCHAR(100) NOT NULL UNIQUE,
    country       VARCHAR(50)  NOT NULL
);

CREATE TABLE analytics.dim_equipment (
    equipment_id      VARCHAR(10) PRIMARY KEY,
    site_id           VARCHAR(10) NOT NULL REFERENCES analytics.dim_customer_site (site_id),
    model_name        VARCHAR(20) NOT NULL,
    category          VARCHAR(30) NOT NULL,
    installation_date DATE        NOT NULL,
    warranty_end_date DATE        NOT NULL,
    CHECK (warranty_end_date > installation_date)
);

-- ============ FACT TABLES (the events) ============

CREATE TABLE analytics.fact_service_request (
    request_id                VARCHAR(10) PRIMARY KEY,
    equipment_id              VARCHAR(10) NOT NULL REFERENCES analytics.dim_equipment (equipment_id),
    site_id                   VARCHAR(10) NOT NULL REFERENCES analytics.dim_customer_site (site_id),
    technician_id             VARCHAR(10) NOT NULL REFERENCES analytics.dim_technician (technician_id),
    priority                  VARCHAR(10) NOT NULL CHECK (priority IN ('Critical','High','Medium','Low')),
    status                    VARCHAR(10) NOT NULL CHECK (status IN ('Open','Resolved')),
    created_at                TIMESTAMP   NOT NULL,
    first_response_at         TIMESTAMP,
    resolved_at               TIMESTAMP,
    sla_response_target_hours INTEGER     NOT NULL,
    sla_resolve_target_hours  INTEGER     NOT NULL,
    CHECK (resolved_at IS NULL OR resolved_at >= created_at)
);

CREATE TABLE analytics.fact_work_order (
    work_order_id       VARCHAR(10) PRIMARY KEY,
    request_id          VARCHAR(10) UNIQUE REFERENCES analytics.fact_service_request (request_id),
    equipment_id        VARCHAR(10) NOT NULL REFERENCES analytics.dim_equipment (equipment_id),
    technician_id       VARCHAR(10) NOT NULL REFERENCES analytics.dim_technician (technician_id),
    maintenance_type    VARCHAR(12) NOT NULL CHECK (maintenance_type IN ('Preventive','Corrective')),
    status              VARCHAR(12) NOT NULL CHECK (status IN ('Completed','In Progress')),
    machine_stopped_at  TIMESTAMP,
    repair_started_at   TIMESTAMP   NOT NULL,
    completed_at        TIMESTAMP,
    downtime_hours      NUMERIC(8,2),
    active_repair_hours NUMERIC(8,2),
    labour_cost         NUMERIC(10,2),
    CHECK (completed_at IS NULL OR completed_at >= repair_started_at)
);

CREATE TABLE analytics.fact_part_usage (
    part_usage_id    VARCHAR(10)   PRIMARY KEY,
    work_order_id    VARCHAR(10)   NOT NULL REFERENCES analytics.fact_work_order (work_order_id),
    part_id          VARCHAR(10)   NOT NULL REFERENCES analytics.dim_spare_part