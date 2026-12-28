-- MySQL 8.0+ schema and governance views for AB/Walmart pricing analytics.
-- Run this script with a MySQL account that can create databases, tables, and views.

CREATE DATABASE IF NOT EXISTS ab_walmart_pricing
  CHARACTER SET utf8mb4
  COLLATE utf8mb4_unicode_ci;

USE ab_walmart_pricing;

CREATE TABLE IF NOT EXISTS dim_item (
  sku_id VARCHAR(20) NOT NULL,
  brand VARCHAR(100) NOT NULL,
  sub_category VARCHAR(100) NOT NULL,
  pack_size SMALLINT UNSIGNED NOT NULL,
  package_type VARCHAR(30) NOT NULL,
  base_ab_fob_cost DECIMAL(12,2) NOT NULL,
  base_wholesaler_cost DECIMAL(12,2) NOT NULL,
  base_walmart_retail_price DECIMAL(12,2) NOT NULL,
  PRIMARY KEY (sku_id),
  KEY ix_dim_item_brand_category (brand, sub_category),
  KEY ix_dim_item_pack_size (pack_size),
  CONSTRAINT chk_dim_item_pack_size CHECK (pack_size > 0),
  CONSTRAINT chk_dim_item_costs CHECK (
    base_ab_fob_cost >= 0
    AND base_wholesaler_cost >= 0
    AND base_walmart_retail_price >= 0
  )
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS dim_wholesaler_agreement (
  wholesaler_id VARCHAR(20) NOT NULL,
  wholesaler_name VARCHAR(150) NOT NULL,
  region VARCHAR(50) NOT NULL,
  contracted_coop_promo_split_pct DECIMAL(6,4) NOT NULL
    COMMENT 'Fraction of total promotional allowance funded by wholesaler.',
  agreed_wholesaler_markup_pct DECIMAL(6,4) NOT NULL,
  equity_agreement_tier VARCHAR(30) NOT NULL,
  PRIMARY KEY (wholesaler_id),
  KEY ix_dim_wholesaler_region (region),
  KEY ix_dim_wholesaler_tier (equity_agreement_tier),
  CONSTRAINT chk_wholesaler_coop_split CHECK (
    contracted_coop_promo_split_pct BETWEEN 0 AND 1
  ),
  CONSTRAINT chk_wholesaler_markup CHECK (agreed_wholesaler_markup_pct >= 0)
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS dim_store (
  store_id INT NOT NULL,
  store_format VARCHAR(50) NOT NULL,
  region VARCHAR(50) NOT NULL,
  state CHAR(2) NOT NULL,
  wholesaler_id VARCHAR(20) NOT NULL,
  PRIMARY KEY (store_id),
  KEY ix_dim_store_region_state (region, state),
  KEY ix_dim_store_wholesaler (wholesaler_id),
  CONSTRAINT fk_dim_store_wholesaler
    FOREIGN KEY (wholesaler_id)
    REFERENCES dim_wholesaler_agreement (wholesaler_id)
    ON UPDATE CASCADE
    ON DELETE RESTRICT
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS dim_trade_budget (
  budget_id VARCHAR(20) NOT NULL,
  quarter ENUM('Q1', 'Q2', 'Q3', 'Q4') NOT NULL,
  brand VARCHAR(100) NOT NULL,
  region VARCHAR(50) NOT NULL,
  allocated_trade_budget_usd DECIMAL(14,2) NOT NULL,
  PRIMARY KEY (budget_id),
  UNIQUE KEY uq_dim_trade_budget_period (quarter, brand, region),
  KEY ix_dim_trade_budget_brand_region (brand, region, quarter),
  CONSTRAINT chk_trade_budget_amount CHECK (allocated_trade_budget_usd >= 0)
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS fact_dsmt_cost_submissions (
  submission_id VARCHAR(30) NOT NULL,
  sku_id VARCHAR(20) NOT NULL,
  region VARCHAR(50) NOT NULL,
  effective_week_start DATE NOT NULL,
  old_wholesaler_cost DECIMAL(12,2) NOT NULL,
  new_wholesaler_cost DECIMAL(12,2) NOT NULL,
  recommended_walmart_retail_price DECIMAL(12,2) NOT NULL,
  submission_status VARCHAR(30) NOT NULL,
  row_hash CHAR(64) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
  loaded_at DATETIME(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6),
  PRIMARY KEY (submission_id),
  KEY ix_dsmt_sku_effective_region (sku_id, effective_week_start, region),
  KEY ix_dsmt_region_effective (region, effective_week_start),
  KEY ix_dsmt_row_hash (row_hash),
  CONSTRAINT fk_dsmt_item
    FOREIGN KEY (sku_id)
    REFERENCES dim_item (sku_id)
    ON UPDATE CASCADE
    ON DELETE RESTRICT,
  CONSTRAINT chk_dsmt_costs CHECK (
    old_wholesaler_cost >= 0
    AND new_wholesaler_cost >= 0
    AND recommended_walmart_retail_price >= 0
  )
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS fact_promotions (
  promo_id VARCHAR(30) NOT NULL,
  sku_id VARCHAR(20) NOT NULL,
  region VARCHAR(50) NOT NULL,
  promo_type VARCHAR(30) NOT NULL,
  promo_mechanic VARCHAR(150) NOT NULL,
  start_week TINYINT UNSIGNED NOT NULL,
  end_week TINYINT UNSIGNED NOT NULL,
  ab_allowance_per_unit DECIMAL(12,2) NOT NULL,
  expected_wholesaler_coop_per_unit DECIMAL(12,2) NOT NULL,
  row_hash CHAR(64) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
  loaded_at DATETIME(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6),
  PRIMARY KEY (promo_id),
  KEY ix_promo_sku_region_weeks (sku_id, region, start_week, end_week),
  KEY ix_promo_type_weeks (promo_type, start_week, end_week),
  KEY ix_promo_row_hash (row_hash),
  CONSTRAINT fk_promo_item
    FOREIGN KEY (sku_id)
    REFERENCES dim_item (sku_id)
    ON UPDATE CASCADE
    ON DELETE RESTRICT,
  CONSTRAINT chk_promo_weeks CHECK (
    start_week BETWEEN 1 AND 52
    AND end_week BETWEEN start_week AND 52
  ),
  CONSTRAINT chk_promo_allowances CHECK (
    ab_allowance_per_unit >= 0
    AND expected_wholesaler_coop_per_unit >= 0
  )
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS fact_pos_weekly (
  pos_record_id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  week_num TINYINT UNSIGNED NOT NULL,
  week_start_date DATE NOT NULL,
  store_id INT NOT NULL,
  sku_id VARCHAR(20) NOT NULL,
  wholesaler_id VARCHAR(20) NOT NULL,
  promo_id VARCHAR(30) NULL,
  baseline_units INT UNSIGNED NOT NULL,
  actual_units_sold INT UNSIGNED NOT NULL,
  on_hand_inventory_units INT UNSIGNED NOT NULL,
  actual_ab_fob_cost DECIMAL(12,2) NOT NULL,
  actual_wholesaler_invoiced_cost DECIMAL(12,2) NOT NULL,
  actual_wholesaler_coop_paid DECIMAL(14,2) NOT NULL
    COMMENT 'Total coop paid for this store/SKU/week, not a per-unit amount.',
  actual_walmart_retail_price DECIMAL(12,2) NOT NULL,
  gross_pos_sales_usd DECIMAL(14,2) NOT NULL,
  circana_category_total_sales_usd DECIMAL(16,2) NOT NULL,
  row_hash CHAR(64) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
  loaded_at DATETIME(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6),
  PRIMARY KEY (pos_record_id),
  UNIQUE KEY uq_fact_pos_row_hash (row_hash),
  KEY ix_pos_week_store_sku (week_start_date, store_id, sku_id),
  KEY ix_pos_sku_week_wholesaler (sku_id, week_start_date, wholesaler_id),
  KEY ix_pos_store_sku_week (store_id, sku_id, week_num),
  KEY ix_pos_promo_week (promo_id, week_num),
  KEY ix_pos_week_num (week_num),
  CONSTRAINT fk_pos_store
    FOREIGN KEY (store_id)
    REFERENCES dim_store (store_id)
    ON UPDATE CASCADE
    ON DELETE RESTRICT,
  CONSTRAINT fk_pos_item
    FOREIGN KEY (sku_id)
    REFERENCES dim_item (sku_id)
    ON UPDATE CASCADE
    ON DELETE RESTRICT,
  CONSTRAINT fk_pos_wholesaler
    FOREIGN KEY (wholesaler_id)
    REFERENCES dim_wholesaler_agreement (wholesaler_id)
    ON UPDATE CASCADE
    ON DELETE RESTRICT,
  CONSTRAINT fk_pos_promo
    FOREIGN KEY (promo_id)
    REFERENCES fact_promotions (promo_id)
    ON UPDATE CASCADE
    ON DELETE RESTRICT,
  CONSTRAINT chk_pos_week CHECK (week_num BETWEEN 1 AND 52),
  CONSTRAINT chk_pos_costs_and_sales CHECK (
    actual_ab_fob_cost >= 0
    AND actual_wholesaler_invoiced_cost >= 0
    AND actual_wholesaler_coop_paid >= 0
    AND actual_walmart_retail_price >= 0
    AND gross_pos_sales_usd >= 0
    AND circana_category_total_sales_usd >= 0
  )
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS etl_batch_log (
  batch_id VARCHAR(36) NOT NULL,
  run_timestamp DATETIME(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6),
  `mode` VARCHAR(20) NOT NULL,
  rows_inserted BIGINT UNSIGNED NOT NULL DEFAULT 0,
  duration_seconds DECIMAL(12,3) NOT NULL DEFAULT 0.000,
  status VARCHAR(20) NOT NULL,
  PRIMARY KEY (batch_id),
  KEY ix_etl_batch_run_timestamp (run_timestamp),
  KEY ix_etl_batch_status (status)
) ENGINE=InnoDB;

-- Audits approved DSMT submissions against the latest effective submission per
-- POS row. Leakage is the missing retail price recovery multiplied by units sold.
CREATE OR REPLACE VIEW vw_dsmt_price_compliance_audit AS
WITH ranked_applicable_submissions AS (
  SELECT
    p.pos_record_id,
    p.week_num,
    p.week_start_date,
    p.store_id,
    s.region,
    s.state,
    p.sku_id,
    d.submission_id,
    d.effective_week_start,
    d.old_wholesaler_cost,
    d.new_wholesaler_cost,
    d.recommended_walmart_retail_price,
    p.actual_wholesaler_invoiced_cost,
    p.actual_walmart_retail_price,
    p.actual_units_sold,
    ROW_NUMBER() OVER (
      PARTITION BY p.pos_record_id
      ORDER BY d.effective_week_start DESC, d.submission_id DESC
    ) AS submission_rank
  FROM fact_pos_weekly AS p
  INNER JOIN dim_store AS s
    ON s.store_id = p.store_id
  INNER JOIN fact_dsmt_cost_submissions AS d
    ON d.sku_id = p.sku_id
   AND d.region = s.region
   AND p.week_start_date >= d.effective_week_start
   AND d.submission_status = 'Approved'
)
SELECT
  pos_record_id,
  submission_id,
  week_num,
  week_start_date,
  store_id,
  region,
  state,
  sku_id,
  effective_week_start,
  old_wholesaler_cost,
  new_wholesaler_cost,
  actual_wholesaler_invoiced_cost,
  recommended_walmart_retail_price,
  actual_walmart_retail_price,
  actual_units_sold,
  CASE
    WHEN actual_walmart_retail_price < recommended_walmart_retail_price
      THEN 'NON_COMPLIANT_PRICE_LAG'
    ELSE 'COMPLIANT'
  END AS compliance_status,
  CASE
    WHEN actual_walmart_retail_price < recommended_walmart_retail_price
      THEN (recommended_walmart_retail_price - actual_walmart_retail_price)
           * actual_units_sold
    ELSE 0.00
  END AS retail_margin_leakage_usd
FROM ranked_applicable_submissions
WHERE submission_rank = 1;

-- Compares paid coop per unit to the promotion's expected contractual amount.
-- Leakage is reported only when units were sold and payment is below expectation.
CREATE OR REPLACE VIEW vw_wholesaler_equity_audit AS
SELECT
  p.pos_record_id,
  p.week_num,
  p.week_start_date,
  p.store_id,
  s.region,
  p.sku_id,
  p.promo_id,
  promo.promo_type,
  p.wholesaler_id,
  agreement.wholesaler_name,
  agreement.equity_agreement_tier,
  agreement.contracted_coop_promo_split_pct,
  promo.ab_allowance_per_unit,
  promo.expected_wholesaler_coop_per_unit
    AS promo_expected_wholesaler_coop_per_unit,
  promo.ab_allowance_per_unit
    * agreement.contracted_coop_promo_split_pct
    AS contracted_expected_wholesaler_coop_per_unit,
  CASE
    WHEN p.actual_units_sold > 0
      THEN p.actual_wholesaler_coop_paid / p.actual_units_sold
    ELSE 0.00
  END AS actual_wholesaler_coop_paid_per_unit,
  p.actual_units_sold,
  CASE
    WHEN p.actual_units_sold > 0
     AND p.actual_wholesaler_coop_paid / p.actual_units_sold
         < GREATEST(
           promo.expected_wholesaler_coop_per_unit,
           promo.ab_allowance_per_unit
             * agreement.contracted_coop_promo_split_pct
         )
      THEN 'UNDERPAID'
    ELSE 'COMPLIANT'
  END AS equity_compliance_status,
  CASE
    WHEN p.actual_units_sold > 0
      THEN GREATEST(
        GREATEST(
          promo.expected_wholesaler_coop_per_unit,
          promo.ab_allowance_per_unit
            * agreement.contracted_coop_promo_split_pct
        ) * p.actual_units_sold
        - p.actual_wholesaler_coop_paid,
        0.00
      )
    ELSE 0.00
  END AS wholesaler_leakage_usd
FROM fact_pos_weekly AS p
INNER JOIN fact_promotions AS promo
  ON promo.promo_id = p.promo_id
 AND promo.sku_id = p.sku_id
 AND p.week_num BETWEEN promo.start_week AND promo.end_week
INNER JOIN dim_store AS s
  ON s.store_id = p.store_id
 AND s.region = promo.region
INNER JOIN dim_wholesaler_agreement AS agreement
  ON agreement.wholesaler_id = p.wholesaler_id;

-- Promo ROI uses incremental Walmart gross margin less AB allowance spend.
-- Budget utilization is total promotional AB spend for the brand/region/quarter.
CREATE OR REPLACE VIEW vw_promo_roi_and_budget_tracker AS
WITH promo_aggregates AS (
  SELECT
    p.promo_id,
    item.brand,
    store.region,
    CONCAT('Q', QUARTER(p.week_start_date)) AS `quarter`,
    promo.promo_type,
    SUM(p.actual_units_sold - p.baseline_units) AS incremental_units,
    SUM(
      (p.actual_units_sold - p.baseline_units)
      * (p.actual_walmart_retail_price - p.actual_wholesaler_invoiced_cost)
    ) AS incremental_gross_margin_usd,
    SUM(promo.ab_allowance_per_unit * p.actual_units_sold)
      AS total_ab_trade_spend_usd
  FROM fact_pos_weekly AS p
  INNER JOIN fact_promotions AS promo
    ON promo.promo_id = p.promo_id
   AND promo.sku_id = p.sku_id
   AND p.week_num BETWEEN promo.start_week AND promo.end_week
  INNER JOIN dim_item AS item
    ON item.sku_id = p.sku_id
  INNER JOIN dim_store AS store
    ON store.store_id = p.store_id
   AND store.region = promo.region
  GROUP BY
    p.promo_id,
    item.brand,
    store.region,
    CONCAT('Q', QUARTER(p.week_start_date)),
    promo.promo_type
),
budgeted_promos AS (
  SELECT
    promo_aggregates.*,
    budget.allocated_trade_budget_usd
  FROM promo_aggregates
  LEFT JOIN dim_trade_budget AS budget
    ON budget.quarter = promo_aggregates.`quarter`
   AND budget.brand = promo_aggregates.brand
   AND budget.region = promo_aggregates.region
)
SELECT
  promo_id,
  brand,
  region,
  `quarter`,
  promo_type,
  incremental_units,
  incremental_gross_margin_usd,
  total_ab_trade_spend_usd,
  CASE
    WHEN total_ab_trade_spend_usd > 0
      THEN (
        (incremental_gross_margin_usd - total_ab_trade_spend_usd)
        / total_ab_trade_spend_usd
      ) * 100
    ELSE NULL
  END AS net_promo_roi_pct,
  allocated_trade_budget_usd,
  CASE
    WHEN allocated_trade_budget_usd > 0
      THEN (
        SUM(total_ab_trade_spend_usd) OVER (
          PARTITION BY brand, region, `quarter`
        ) / allocated_trade_budget_usd
      ) * 100
    ELSE NULL
  END AS budget_utilization_pct
FROM budgeted_promos;

-- The source facts contain neither separate AB sell-in revenue nor AB COGS.
-- actual_ab_fob_cost is used as the FOB sell-in proxy for net revenue;
-- ab_gross_margin_pct is a channel-margin proxy based on wholesale invoice
-- less FOB cost, net of AB allowances. Use finance COGS for true AB gross margin.
CREATE OR REPLACE VIEW vw_jbp_executive_scorecard AS
WITH scorecard_base AS (
  SELECT
    YEAR(p.week_start_date) AS calendar_year,
    QUARTER(p.week_start_date) AS quarter_num,
    p.week_num,
    p.week_start_date,
    item.brand,
    item.pack_size,
    store.region,
    p.actual_units_sold,
    p.actual_ab_fob_cost,
    p.actual_wholesaler_invoiced_cost,
    p.actual_wholesaler_coop_paid,
    p.actual_walmart_retail_price,
    p.gross_pos_sales_usd,
    p.circana_category_total_sales_usd,
    COALESCE(promo.ab_allowance_per_unit, 0.00) AS ab_allowance_per_unit,
    p.actual_ab_fob_cost * p.actual_units_sold
      - COALESCE(promo.ab_allowance_per_unit, 0.00) * p.actual_units_sold
      AS ab_net_revenue_line_usd,
    (
      p.actual_wholesaler_invoiced_cost - p.actual_ab_fob_cost
    ) * p.actual_units_sold
      - COALESCE(promo.ab_allowance_per_unit, 0.00) * p.actual_units_sold
      AS ab_margin_proxy_line_usd,
    p.actual_wholesaler_invoiced_cost * p.actual_units_sold
      - COALESCE(promo.ab_allowance_per_unit, 0.00) * p.actual_units_sold
      AS ab_margin_proxy_revenue_line_usd,
    p.gross_pos_sales_usd
      - p.actual_wholesaler_invoiced_cost * p.actual_units_sold
      + p.actual_wholesaler_coop_paid
      AS walmart_retail_margin_line_usd
  FROM fact_pos_weekly AS p
  INNER JOIN dim_item AS item
    ON item.sku_id = p.sku_id
  INNER JOIN dim_store AS store
    ON store.store_id = p.store_id
  LEFT JOIN fact_promotions AS promo
    ON promo.promo_id = p.promo_id
   AND promo.sku_id = p.sku_id
   AND promo.region = store.region
   AND p.week_num BETWEEN promo.start_week AND promo.end_week
),
market_by_store_week AS (
  SELECT
    calendar_year,
    quarter_num,
    week_num,
    week_start_date,
    region,
    store_id,
    MAX(circana_category_total_sales_usd) AS category_sales_usd
  FROM (
    SELECT
      YEAR(p.week_start_date) AS calendar_year,
      QUARTER(p.week_start_date) AS quarter_num,
      p.week_num,
      p.week_start_date,
      store.region,
      p.store_id,
      p.circana_category_total_sales_usd
    FROM fact_pos_weekly AS p
    INNER JOIN dim_store AS store
      ON store.store_id = p.store_id
  ) AS store_week_rows
  GROUP BY
    calendar_year,
    quarter_num,
    week_num,
    week_start_date,
    region,
    store_id
),
market_by_week_region AS (
  SELECT
    calendar_year,
    quarter_num,
    week_num,
    week_start_date,
    region,
    SUM(category_sales_usd) AS category_sales_usd
  FROM market_by_store_week
  GROUP BY calendar_year, quarter_num, week_num, week_start_date, region
),
market_by_quarter_region AS (
  SELECT
    calendar_year,
    quarter_num,
    region,
    SUM(category_sales_usd) AS category_sales_usd
  FROM market_by_week_region
  GROUP BY calendar_year, quarter_num, region
),
weekly_aggregate AS (
  SELECT
    calendar_year,
    quarter_num,
    week_num,
    week_start_date,
    brand,
    pack_size,
    region,
    SUM(ab_net_revenue_line_usd) AS ab_net_revenue_usd,
    SUM(ab_margin_proxy_line_usd) AS ab_margin_proxy_usd,
    SUM(ab_margin_proxy_revenue_line_usd) AS ab_margin_proxy_revenue_usd,
    SUM(walmart_retail_margin_line_usd) AS walmart_retail_margin_usd,
    SUM(gross_pos_sales_usd) AS gross_pos_sales_usd
  FROM scorecard_base
  GROUP BY
    calendar_year,
    quarter_num,
    week_num,
    week_start_date,
    brand,
    pack_size,
    region
),
quarterly_aggregate AS (
  SELECT
    calendar_year,
    quarter_num,
    brand,
    pack_size,
    region,
    SUM(ab_net_revenue_line_usd) AS ab_net_revenue_usd,
    SUM(ab_margin_proxy_line_usd) AS ab_margin_proxy_usd,
    SUM(ab_margin_proxy_revenue_line_usd) AS ab_margin_proxy_revenue_usd,
    SUM(walmart_retail_margin_line_usd) AS walmart_retail_margin_usd,
    SUM(gross_pos_sales_usd) AS gross_pos_sales_usd
  FROM scorecard_base
  GROUP BY calendar_year, quarter_num, brand, pack_size, region
)
SELECT
  'WEEKLY' AS period_grain,
  weekly.week_start_date AS period_start_date,
  weekly.calendar_year,
  weekly.week_num,
  CONCAT('Q', weekly.quarter_num) AS `quarter`,
  weekly.brand,
  weekly.pack_size,
  weekly.region,
  weekly.ab_net_revenue_usd,
  100 * weekly.ab_margin_proxy_usd
    / NULLIF(weekly.ab_margin_proxy_revenue_usd, 0) AS ab_gross_margin_pct,
  weekly.walmart_retail_margin_usd,
  100 * weekly.walmart_retail_margin_usd
    / NULLIF(weekly.gross_pos_sales_usd, 0) AS walmart_retail_margin_pct,
  100 * weekly.gross_pos_sales_usd
    / NULLIF(market.category_sales_usd, 0) AS circana_market_share_pct
FROM weekly_aggregate AS weekly
INNER JOIN market_by_week_region AS market
  ON market.calendar_year = weekly.calendar_year
 AND market.quarter_num = weekly.quarter_num
 AND market.week_num = weekly.week_num
 AND market.region = weekly.region

UNION ALL

SELECT
  'QUARTERLY' AS period_grain,
  STR_TO_DATE(
    CONCAT(
      quarterly.calendar_year,
      '-',
      LPAD((quarterly.quarter_num - 1) * 3 + 1, 2, '0'),
      '-01'
    ),
    '%Y-%m-%d'
  ) AS period_start_date,
  quarterly.calendar_year,
  CAST(NULL AS UNSIGNED) AS week_num,
  CONCAT('Q', quarterly.quarter_num) AS `quarter`,
  quarterly.brand,
  quarterly.pack_size,
  quarterly.region,
  quarterly.ab_net_revenue_usd,
  100 * quarterly.ab_margin_proxy_usd
    / NULLIF(quarterly.ab_margin_proxy_revenue_usd, 0) AS ab_gross_margin_pct,
  quarterly.walmart_retail_margin_usd,
  100 * quarterly.walmart_retail_margin_usd
    / NULLIF(quarterly.gross_pos_sales_usd, 0) AS walmart_retail_margin_pct,
  100 * quarterly.gross_pos_sales_usd
    / NULLIF(market.category_sales_usd, 0) AS circana_market_share_pct
FROM quarterly_aggregate AS quarterly
INNER JOIN market_by_quarter_region AS market
  ON market.calendar_year = quarterly.calendar_year
 AND market.quarter_num = quarterly.quarter_num
 AND market.region = quarterly.region;
