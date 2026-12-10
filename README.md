# 🏥 Healthcare Claims Analysis: Where Is the Money Going?

## 📌 Project Overview

### Project Introduction
Acting as a Data Analyst for a health insurance company, this end-to-end analytics project examines synthetic healthcare claims and member enrollment data to uncover primary cost drivers, reimbursement behavior, and preventable financial losses. Using **MySQL** for data auditing, cleaning, and exploratory querying alongside **Power BI** for interactive data modeling and executive visualization, the analysis translates raw billing records into actionable cost-containment recommendations.

### Project Objective
The primary objective is to determine **why the health insurance company is losing money** by breaking down healthcare spending across service categories, clinical codes, individual members, and billed-vs-paid reimbursement patterns. Specifically, this project answers four core business questions:

1. **Which claim types are the most expensive?**
2. **Which CPT and ICD codes drive the highest spending?**
3. **Which members account for the largest share of total costs?**
4. **How do billed amounts compare to paid amounts?**

### Tools Used
* **MySQL Workbench:** Schema standardization, data quality auditing, cleaning, and exploratory SQL analysis.
* **Power BI Desktop:** Star-schema data modeling (`members` 1:* `claims`), Power Query data-type handling, DAX measures, and a 3-page interactive executive dashboard.

---

## 🛠️ Data Preparation & SQL Analysis

### 🧹 Data Cleaning
Before modeling in Power BI, both raw tables (`440` claims and `100` members) were audited and cleaned in MySQL (`cleaning data.sql`) to protect spend accuracy without distorting source records:

* **Preserved Active Members & Converted Date Columns:** Replaced `15` blank string (`''`) values in `enrollment_end_date` with proper `NULL`s—preserving currently active policyholders—and converted all `M/D/YYYY` text dates into standard `DATE` columns.

  ```sql
  UPDATE members
  SET enrollment_end_date = NULL
  WHERE TRIM(enrollment_end_date) = ''; -- 15 active members retained as NULL

  UPDATE members
  SET
      enrollment_start_date = STR_TO_DATE(enrollment_start_date, '%m/%d/%Y'),
      enrollment_end_date   = STR_TO_DATE(enrollment_end_date, '%m/%d/%Y');

  ALTER TABLE members
      MODIFY COLUMN enrollment_start_date DATE,
      MODIFY COLUMN enrollment_end_date DATE;
  ```

* **Cleaned `cpt_code` Placeholders & Restored Leading Zeros:** Cast `cpt_code` from `INT` to `VARCHAR(10)`, converted `2` placeholder `'0'` pharmacy codes to `NULL`, restored stripped leading zeros across `70` claims via `LPAD`, and restored the 7-digit anomaly `0210090` to match the raw CSV (retained to avoid understating `$9,800` in paid spend).

  ```sql
  ALTER TABLE claims
      MODIFY COLUMN provider_id VARCHAR(20),
      MODIFY COLUMN claim_type  VARCHAR(30),
      MODIFY COLUMN cpt_code    VARCHAR(10),
      MODIFY COLUMN icd_code    VARCHAR(20);

  UPDATE claims
  SET cpt_code = NULL
  WHERE cpt_code = '0'; -- 2 Pharmacy claims with non-applicable CPT code

  UPDATE claims
  SET cpt_code = LPAD(cpt_code, 5, '0')
  WHERE cpt_code IS NOT NULL
    AND LENGTH(cpt_code) < 5; -- 70 rows updated (e.g., 123 -> 00123)

  UPDATE claims
  SET cpt_code = '0210090'
  WHERE cpt_code = '210090'; -- Restored leading zero; logged as data quality anomaly
  ```

* **Audited & Standardized Malformed ICD-10 Codes:** Validated `icd_code` formatting with `REGEXP`, flagging `A123` and `A123.4`. Standardized `A123` to `A12.3` after confirming matching provider (`PRV00001`) and service patterns, while keeping `A123.4` untouched to avoid guessing. Verified zero duplicate `claim_id` records.

  ```sql
  SELECT icd_code, COUNT(*) AS claim_count, SUM(paid_amount) AS total_paid
  FROM claims
  WHERE icd_code IS NOT NULL
    AND icd_code NOT REGEXP '^[A-Z][0-9][0-9A-Z](\\.[A-Z0-9]{1,4})?$'
  GROUP BY icd_code; -- Flagged 2 non-standard codes: A123 (2 rows) & A123.4 (1 row)

  UPDATE claims
  SET icd_code = 'A12.3'
  WHERE icd_code = 'A123'; -- Standardized based on matching provider & claim pattern
  ```

### 🔍 Data Exploration
Key MySQL queries (`data exploration.sql`) used to answer the four project questions and cross-validate all Power BI DAX measures:

* **Claim Type Cost Breakdown (Q1):** Ranked all 5 service categories by total billed, total paid, and claim volume.

  ```sql
  SELECT
      claim_type,
      SUM(billed_amount) AS total_billed_amount,
      SUM(paid_amount)   AS total_paid_amount,
      COUNT(claim_id)    AS number_of_claims
  FROM claims
  GROUP BY claim_type
  ORDER BY total_paid_amount DESC;
  -- Inpatient leads at $1,074,056 paid (97 claims); Outpatient leads volume (105 claims)
  ```

* **High-Cost Procedures & Above-Average Claims (Q2):** Identified top spending CPT/ICD codes and isolated individual claims exceeding the `$3,481` overall average paid per claim.

  ```sql
  SELECT cpt_code, paid_amount
  FROM claims
  WHERE paid_amount > (SELECT SUM(paid_amount) / COUNT(claim_id) FROM claims)
  ORDER BY paid_amount DESC;
  -- 139 claims exceed the $3,481 average paid per claim; CPT 45678 peaks at $35,000
  ```

* **Member Eligibility & Claims Leakage Audit (Q3):** Joined `claims` to `members` to flag claims processed before enrollment start or after contract termination, quantifying preventable out-of-coverage payouts.

  ```sql
  SELECT
      COUNT(*)           AS invalid_bill_count,
      SUM(c.billed_amount) AS total_invalid_bill,
      SUM(c.paid_amount)   AS total_invalid_paid
  FROM claims c
  LEFT JOIN members m
      ON c.member_id = m.member_id
  WHERE m.member_id IS NULL
     OR c.claim_date < m.enrollment_start_date
     OR (m.enrollment_end_date IS NOT NULL AND c.claim_date > m.enrollment_end_date);
  -- 261 invalid claims (59.32% of volume) | $1,114,115 billed | $819,889 paid (53.53% of total spend)
  ```

* **Billed vs. Paid Ratio & Overpayment Check (Q4):** Evaluated claim-level reimbursement ratios by service type and audited for `$0`-paid denials or `>100%` overpayments.

  ```sql
  SELECT
      claim_type,
      ROUND(AVG(paid_amount / billed_amount), 4) AS avg_claim_paid_ratio
  FROM claims
  GROUP BY claim_type
  ORDER BY avg_claim_paid_ratio DESC;
  -- Lab (0.9148), Pharmacy (0.8892), Outpatient (0.8348), Emergency (0.7849), Inpatient (0.7554)

  SELECT
      COUNT(CASE WHEN paid_amount = 0 THEN 1 END)             AS zero_paid_claims,
      COUNT(CASE WHEN paid_amount > billed_amount THEN 1 END) AS overpaid_claims,
      MIN(paid_amount / billed_amount)                        AS min_ratio,
      MAX(paid_amount / billed_amount)                        AS max_ratio
  FROM claims
  WHERE billed_amount > 0;
  -- 2 zero-paid claims ($15,460 billed) | 0 overpaid claims | Range: 0.0000 to 1.0000
  ```

---

## 📊 Key Findings

Across **440 claims** and **100 members**, total billed charges reached **$2,039,202** with **$1,531,769** paid out (an overall dollar-weighted reimbursement rate of **75.12%**, an unweighted claim-level average of **83.0%**, and an average payout of **$3,481 per claim**).

### 1. Which claim types are the most expensive?
| Claim Type | Rank | Total Billed | Total Paid | % of Total Paid | Number of Claims | Avg Claim Paid Ratio |
| :--- | :---: | :---: | :---: | :---: | :---: | :---: |
| **Inpatient** | 1 | $1,456,302 | $1,074,056 | 70.12% | 97 | 75.54% |
| **Emergency** | 2 | $384,242 | $294,442 | 19.22% | 88 | 78.49% |
| **Outpatient** | 3 | $160,722 | $129,054 | 8.43% | 105 | 83.48% |
| **Lab** | 4 | $25,790 | $23,413 | 1.53% | 76 | 91.48% |
| **Pharmacy** | 5 | $12,146 | $10,804 | 0.71% | 74 | 88.92% |
| **Total** | — | **$2,039,202** | **$1,531,769** | **100.00%** | **440** | **83.00%** |

* **Inpatient care dominates total spend:** Despite ranking second in claim volume (`97` claims vs. `105` Outpatient claims), Inpatient care accounts for **70.12% ($1.07M)** of all paid dollars.
* **Acute care concentration:** Together, **Inpatient and Emergency** represent **89.34% ($1.37M)** of total insurance payouts while accounting for just `42.05%` of claim volume.

### 2. Which CPT and ICD codes drive the highest spending?
* **Top CPT Procedures:** The top 10 CPT codes account for **~$956.4K (62.4%)** of total paid spend, led by `67890` (**$242.74K**), `23456` (**$203.79K**), `00123` (**$122.01K**), and `12345` (**$115.24K**).
* **Top ICD Diagnoses:** The top 10 ICD codes represent **~$930.9K (60.8%)** of total spend, led by `I10` (**$249.77K**), `A12.3` (**$157.10K**), `B20` (**$140.99K**), and `B20.1` (**$105.21K**).
* **High Single-Claim Severity:** **139 claims** exceed the `$3,481` overall average payout per claim. Peak single-claim payouts are led by CPT `45678` at **$35.0K** (~10x the overall average), followed by `00123` (**$31.5K**) and `67890` (**$28.0K**).

### 3. Which members account for the largest share of total costs? (Major Leakage Discovery)
* **High-Cost Member Concentration:** The top 10 highest-cost members generate **~$319.9K (20.9%)** of total spending, led by **Member 6 ($43.30K — 72.7% from Inpatient care)**, **Member 32 ($40.08K)**, and **Member 58 ($35.92K)**.
* **Critical Root Cause — Out-of-Coverage Claims Leakage:** Cross-checking claim dates against member enrollment windows uncovered **261 invalid claims (59.32% of all claims)** processed outside active coverage periods, resulting in **$819,889 (53.53% of total paid spend)** in preventable losses compared to **$711,880 (46.47%)** in valid payouts.
* **Top Invalid Spend Drivers:** **Member 58 ($35.9K)**, **Member 82 ($30.7K)**, and **Member 36 ($25.5K)** lead out-of-coverage losses. By service type, **Inpatient ($530.85K, 64.75%)** and **Emergency ($207.02K, 25.25%)** drive **90.0%** of all invalid payouts.

### 4. How do billed amounts compare to paid amounts?
* **Reimbursement Hierarchy:** Across all 440 claims, the claim-level average paid ratio is **83.0%**. Routine services receive higher reimbursement—**Lab (91.5%)**, **Pharmacy (88.9%)**, and **Outpatient (83.5%)**—while acute care receives steeper discounts—**Emergency (78.5%)** and **Inpatient (75.5%)**.
* **Why Claim-Level Average (`83.0%`) Exceeds Dollar-Weighted Ratio (`75.1%`):** High-ticket Inpatient bills carry the lowest payout percentage (`75.5%`), pulling total dollar-weighted reimbursement down by nearly 8 percentage points.
* **Strict Upper Ceiling & Outlier Control:** **Zero overpayments** (`paid_amount > billed_amount`) were found (`max_ratio = 1.00`), **110 claims** were reimbursed at full `100%`, and **2 claims** were paid `$0` (`$15,460` billed: one Inpatient claim and one Pharmacy claim).
* **Provider & CPT Spread:** Across **102 providers**, `PRV00002` accounts for the highest total billed volume (`>$400K`), followed by `PRV00001`. At the procedure level (`125` CPT codes), steep discount outliers include CPT `10001` (`10%` paid ratio, `-73%` vs. benchmark) and `27650` (`40%`, `-43%` vs. benchmark).

---

## 💡 Strategic Recommendations

1. **Implement Automated Pre-Payment Eligibility Checks (Highest Impact):** Enforce automated enrollment-date validation at claim intake to block payouts outside active coverage windows. Closing this single control gap directly addresses **$819.9K (53.5%)** in preventable claims leakage, prioritizing high-dollar Inpatient and Emergency submissions first (`90%` of leakage).
2. **Tighten Inpatient & High-Cost Procedure Utilization Management:** Because Inpatient care represents **70.1%** of total spend and top CPT codes (`67890`, `23456`, `00123`, `12345`) concentrate nearly half of all payouts, introduce prior authorization, length-of-stay reviews, and bundled rate negotiations for top-spend procedures.
3. **Launch Proactive Case Management for Chronic Conditions:** Top ICD codes—led by hypertension (`I10`, `$249.8K`) and recurring high-cost diagnoses (`B20`, `B20.1`, `E11.65`)—indicate preventable acute escalations. Enrolling high-risk members into preventive outpatient and medication adherence programs can shift spend away from costly Inpatient admissions.
4. **Renegotiate High-Volume Provider Contracts & Audit Coding Hygiene:** Review fee schedules with top-billed providers (`PRV00002`, `PRV00001`) and enforce intake validation rules for 5-digit CPT codes and standard ICD-10 formatting to eliminate non-standard entries (`0210090`, `A123.4`) at the source.

---

## 📈 Dashboard Preview

The 3-page interactive Power BI report ([`Healthcare Claims Analysis Dashboard.pbix`](https://github.com/JHchan63/healthcare-claims-analysis-sql-powerbi/blob/main/Healthcare%20Claims%20Analysis%20Dashboard.pbix))/ [`Healthcare Claims Analysis Dashboard.pdf`](https://github.com/JHchan63/healthcare-claims-analysis-sql-powerbi/blob/main/Healthcare%20Claims%20Analysis%20Dashboard.pdf)) is organized as follows:
### 1. Claim Type & CPT/ICD Cost Drivers:
> *Summary cost matrix by claim type, Top 10 CPT & ICD spend bars, and Top 10 Peak Single-Claim Payouts against the `$3,481` average reference line.*
<img width="2075" height="1200" alt="page1_cost_breakdown" src="https://github.com/user-attachments/assets/306b846b-a5f6-4d44-bb64-ebcaa5347b39" />

### 2. Member-Level Spending & Claims Leakage:
> *Top 10 high-cost members stacked by claim type, leakage KPI cards (`$819.89K` / `53.53%`), Top 10 invalid-spend members, and Valid vs. Invalid service breakdowns.*
<img width="2075" height="1200" alt="page2_member_leakage" src="https://github.com/user-attachments/assets/4672e73c-f307-4adf-8c27-fb27bb8bf56a" />

### 3. Billed vs. Paid Ratio & Reimbursement Analysis:
> *Claim-level reimbursement KPIs (`0.83` avg ratio, `2` denied, `110` full-paid), Claim Type paid ratio bar chart, Provider scatter plot across 102 providers, and CPT reimbursement variance table.*
<img width="2075" height="1200" alt="page3_billed_vs_paid" src="https://github.com/user-attachments/assets/3ef3355b-b27a-483e-9591-35c0cbb296ad" />

---

## 📁 Repository Structure

```text
├── Assets/
│   ├── page1_cost_breakdown.jpg               # Claim Type & CPT/ICD Cost Drivers screenshot
│   ├── page2_member_leakage.jpg               # Member-Level Spending & Claims Leakage screenshot
│   └── page3_billed_vs_paid.jpg               # Billed vs. Paid Ratio & Reimbursement screenshot
├── Dataset/
│   ├── claims.csv                             # Raw healthcare claims dataset
│   └── members.csv                            # Raw member enrollment dataset
├── SQL/
│   ├── cleaning data.sql                      # MySQL schema standardization & data cleaning script
│   └── data exploration.sql                   # MySQL exploratory & business analysis queries
├── Healthcare Claims Analysis Dashboard.pbix  # Interactive Power BI report file
├── Healthcare Claims Analysis Dashboard.pdf   # 3-page static report export
├── LICENSE                                    # MIT License
└── README.md                                  # Overall Project Details
```

---

## 📁 Data Source & Acknowledgements

The data utilized in this project is a synthetic dataset sourced from **Analyst Builder**:

* **Dataset:** [Healthcare Claims: Where is the Money Going?](https://analystbuilder.com/projects/healthcare-claims-where-is-the-money-going-TVHLQ)
* **Dataset Owner / Creator:** Analyst Builder
* **Platform:** Analyst Builder
* **Timeframe Covered:** 2022 – 2024 (Claims) | 2018 – 2025 (Member Enrollment)
* **Scope:** 440 healthcare claim records across 100 enrolled members, 5 claim types, 102 providers, and 125 CPT procedure codes.

> **Disclaimer & Attribution:** Special thanks to **Analyst Builder** for creating and making this project scenario and dataset publicly available. This data is utilized strictly for educational, portfolio demonstration, and data modeling purposes. All member, provider, and claims records are synthetic and do not represent real patients or healthcare entities.
