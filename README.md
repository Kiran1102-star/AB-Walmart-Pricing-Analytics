# Anheuser-Busch | Walmart Beverage Pricing, Margin & Promotional Governance Engine

An end-to-end CPG pricing analytics, financial governance, and Joint Business Planning (JBP) simulation system built for **Anheuser-Busch’s Walmart Beverage Account** using **Python, MySQL, Power BI, and Excel**.

---

## 1. Business Problem & Domain Alignment
In the U.S. beer industry's **Three-Tier System** (**Anheuser-Busch → Independent Wholesalers → Walmart Stores**), products move via **Direct Store Delivery (DSD)** rather than centralized retailer warehouses. Maintaining pricing integrity across thousands of stores requires continuous financial reconciliation across:
- **Weekly DSMT Cost Transmissions:** Ensuring store-level retail shelf prices update on schedule after wholesale cost changes.
- **Promotional ROI & Cannibalization:** Measuring net incremental gross profit across **60-Day Rollbacks** vs. **Multi-Buy Quantity Discounts (QD)** while protecting higher-margin core packs.
- **Wholesaler Equity Agreement Compliance:** Auditing distributor co-op promotional funding splits (40% Wholesaler / 60% Manufacturer) to prevent margin leakage.
- **Joint Business Planning (JBP) Storytelling:** Modeling **Pack-Hold** and price-elasticity scenarios that grow both supplier gross margin and Walmart category retail profit.

---

## 2. System Architecture (`Python → MySQL → Power BI → Excel`)

```text
┌───────────────────────────┐     ┌──────────────────────────────────┐
│  1. Python Data & ETL     │     │  2. MySQL Governance Engine      │
│  • generate_ab_pricing... │────▶│  • 4 Dimension Tables (dim_*)    │
│  • load_ab_pricing_to_... │     │  • 4 Fact/Audit Tables (fact_*)  │
│  • SHA-256 Row Hashing    │     │  • 4 Governance Views (vw_*)     │
└───────────────────────────┘     └────────────────┬─────────────────┘
                                                   │
                         ┌─────────────────────────┴─────────────────────────┐
                         ▼                                                   ▼
       ┌───────────────────────────────────┐               ┌───────────────────────────────────┐
       │  3. Power BI Executive Dashboard  │               │  4. Excel What-If JBP Simulator   │
       │  • Page 1: JBP & Pack Architecture│               │  • Tab 1: Executive JBP Scorecard │
       │  • Page 2: Promo ROI & Budgets    │               │  • Tab 2: Price-Pack Elasticity   │
       │  • Page 3: DSMT & Equity Audit    │               │  • Tabs 3–5: Promo, Audits & POS │
       └───────────────────────────────────┘               └───────────────────────────────────┘
```

---

## 3. Repository Structure

```text
AB_Walmart_Pricing_Analytics/
├── data_raw/                                  # Generated and exported CSVs (git-ignored)
├── scripts/
│   ├── generate_ab_pricing_data.py            # Generates 52 weeks x 100 stores x 24 SKUs (124,800 rows)
│   ├── load_ab_pricing_to_mysql.py            # Idempotent MySQL ETL loader with batch audit logging
│   ├── build_executive_excel_model.py         # Automated openpyxl builder for formula-driven JBP model
│   └── generate_pbi_theme.py                  # Custom Anheuser-Busch Navy/Gold Power BI JSON theme
├── sql/
│   └── 01_create_ab_pricing_schema.sql        # Star-schema DDL + 4 automated compliance & ROI views
├── excel/
│   └── AB_Walmart_Pricing_Elasticity_JBP_Model.xlsx  # Five tabs, including Raw_POS_Lookup
├── Power Bi/
│   └── AB_Power BI Dashboard.pbix
├── powerbi/
│   └── ab_theme.json
├── AB_Walmart_Pricing_Analytics_Executive_Brief-v2.pdf
└── README.md
```

---

## 4. Key Analytical Findings & Financial Impact (100-Store Sample)

1. **DSMT Cost-Lag Compliance Audit (`vw_dsmt_price_compliance_audit`):**
   - Detected a **2-week shelf-price transmission lag** across 7 Texas stores (`1026`, `1034`, `1040`, `1043`, `1048`, `1057`, `1098`) following a Week 36 wholesale cost increase on Michelob ULTRA 12-packs (`AB-1008`, `AB-1009`), isolating **$355.50** in recoverable retail margin leakage.
2. **Wholesaler Equity Agreement Co-Op Audit (`vw_wholesaler_equity_audit`):**
   - Reconciled contracted 40% distributor co-op splits across all 8 wholesalers (`WS-01` through `WS-08`), isolating **$759.35** in co-op underpayments by `WS-03` (`Regional Beverage Distributors 03`)—bringing total verified recoverable margin leakage to **$1,114.85** across the sample.
3. **Rollback vs. Quantity Discount (QD) ROI & Cannibalization:**
   - Source-derived promotion results show **Buy-2 Quantity Discounts ("Buy 2 for $38")** at **+32.2% Net Promo ROI**, while **60-Day Rollbacks** produce **-16.5% net ROI** after accounting for adjacent 12-pack cannibalization; portfolio ROI remains negative at **-12.0%** rather than assuming an unverified uplift.
4. **Week 40 Pack-Hold & Elasticity JBP Simulation:**
   - Modeled a **+4.0% price/cost adjustment on 24/30-packs** paired with a **0.0% Pack Hold on 6/12-packs**, expanding supplier gross margin by **+168 bps (+$350.9K)** while growing Walmart retail margin dollars (**+$29.4K**) at a protected **36.0%** retail margin rate.

---

## 5. How to Reproduce Locally

```bash
# 1. Generate synthetic Walmart Scintilla, Circana, DSMT, and Wholesaler datasets
python scripts/generate_ab_pricing_data.py

# 2. Initialize MySQL star schema and governance views
mysql -u root -p < sql/01_create_ab_pricing_schema.sql

# 3. Load data into MySQL with deterministic row hashing
python scripts/load_ab_pricing_to_mysql.py --reset_demo

# 4. Build the formula-driven executive Excel JBP simulator
python scripts/build_executive_excel_model.py
```

---

## Author
**Kiran Choudhary** — Chartered Accountant | Former Walmart Record-to-Report (R2R) Manager | Bentonville, AR
