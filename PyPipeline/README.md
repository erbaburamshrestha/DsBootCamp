# Pipeline 2 — Python + Pandas Medallion Architecture

An end-to-end data pipeline demo built with **Python and Pandas**, using an **HR/corporate domain** (employees, projects, assignments). It follows the **Medallion Architecture** — a layered approach where data is progressively refined from raw JSON ingestion through to business-ready analytics saved as Parquet files.

---

## 📁 Files

```
PyPipeline/
├── CorporateData/mployees.json              # Raw source — employee profiles
├── CorporateData/projects.json              # Raw source — company projects
├── CorporateData/assignments.json           # Raw source — employee ↔ project assignments
├── MedalianArch/Medallion.py                # Full pipeline: Bronze → Silver → Gold
└── output/
    ├── bronze/                 # Parquet files: raw ingested data
    ├── silver/                 # Parquet files: cleaned & validated data
    └── gold/                   # Parquet files: aggregated analytics tables
```

---

## 🗂️ Data Model

The three JSON files form a star-schema-style structure:

```
employees (employee_id PK)
    │
    └──< assignments (assignment_id PK, employee_id FK, project_id FK) >──── projects (project_id PK)
```

| File | Records | Primary Key | Description |
|---|---|---|---|
| `employees.json` | 13 | `employee_id` | Staff details — salary, department, performance |
| `projects.json` | 9 | `project_id` | Project budget, dates, status |
| `assignments.json` | 14 | `assignment_id` | Who works on which project and for how many hours |

### Intentional Data Quality Issues

Each file contains dirty data designed to be caught at the Silver layer:

| Dataset | Issue | Record |
|---|---|---|
| `employees.json` | NULL `employee_id` | "Ghost Record" |
| `employees.json` | Negative salary | E006 (`salary = -500`) |
| `employees.json` | Invalid email format | E008 (`"NOT_AN_EMAIL"`) |
| `employees.json` | NULL `performance_score` | E004 |
| `projects.json` | NULL `project_id` | "Orphan Project" |
| `projects.json` | Negative budget | PRJ005 (`budget = -1000`) |
| `projects.json` | `end_date` before `start_date` | "Orphan Project" |
| `projects.json` | Unknown status value | "Orphan Project" (`"unknown"`) |
| `assignments.json` | NULL `assignment_id` | Last record |
| `assignments.json` | Negative `hours_allocated` | A013 (`hours = -100`) |
| `assignments.json` | Orphan `employee_id` FK | A011 (E999 does not exist) |
| `assignments.json` | Orphan `project_id` FK | A012 (PRJ999 does not exist) |

---

## 🏗️ Medallion Architecture

### 🥉 Bronze — Raw Ingestion

> **Goal:** Load JSON files as-is into DataFrames. No transformations. Stamp with metadata.

- Each JSON file is read directly with `json.load()` → `pd.DataFrame()`
- Two metadata columns are added: `_ingested_at` (UTC timestamp) and `_source_file`
- DataFrames are saved immediately to Parquet — preserving all original values, including nulls and bad data

```python
def ingest_json(filename):
    with open(filename) as f:
        records = json.load(f)
    df = pd.DataFrame(records)
    df["_ingested_at"] = datetime.utcnow().isoformat()
    df["_source_file"] = filename
    return df
```

**Row counts after ingestion:**

| Table | Rows |
|---|---|
| `bronze/employees.parquet` | 13 |
| `bronze/projects.parquet` | 9 |
| `bronze/assignments.parquet` | 14 |

---

### 🥈 Silver — Cleansed & Validated

> **Goal:** Cast types, handle NULLs, reject invalid rows, enforce referential integrity.

Every rejection is logged to the console with a clear reason. Rules applied per dataset:

**`silver_employees`**

| Rule | Action |
|---|---|
| `employee_id` is NULL | Drop row |
| `salary ≤ 0` or non-numeric | Drop row |
| Email does not contain `@` and a valid domain | Drop row |
| `hire_date` cannot be parsed | Drop row |
| `performance_score` is NULL | Keep row (nullable — handled in Gold) |

**`silver_projects`**

| Rule | Action |
|---|---|
| `project_id` is NULL | Drop row |
| `budget ≤ 0` | Drop row |
| Dates are unparseable | Drop row |
| `end_date` is before `start_date` | Drop row |
| `status` not in allowed set | Drop row |

**`silver_assignments`**

| Rule | Action |
|---|---|
| `assignment_id` is NULL | Drop row |
| `hours_allocated ≤ 0` | Drop row |
| `employee_id` not in silver employees | Drop row (orphan FK) |
| `project_id` not in silver projects | Drop row (orphan FK) |

**Row counts after cleaning:**

| Table | Bronze | Silver | Dropped |
|---|---|---|---|
| employees | 13 | 10 | 3 |
| projects | 9 | 7 | 2 |
| assignments | 14 | 9 | 5 |

---

### 🥇 Gold — Business-Ready Analytics

> **Goal:** Join, aggregate, and derive metrics. Output is ready for dashboards and reports.

Three analytics tables are produced:

#### `gold/dept_summary.parquet` — Department Headcount & Salary
Active employees grouped by department.

| Column | Description |
|---|---|
| `department` | Department name |
| `headcount` | Number of active employees |
| `avg_salary` | Mean salary (USD) |
| `avg_perf_score` | Mean performance score (1–5) |

#### `gold/project_financials.parquet` — Project Budget Utilisation
Estimated labour cost vs. approved budget per project.

| Column | Description |
|---|---|
| `project_name` | Project name |
| `status` | active / completed |
| `budget` | Approved budget (USD) |
| `estimated_cost` | Hours × hourly rate (salary ÷ 2080) |
| `budget_utilisation_pct` | `estimated_cost / budget × 100` |
| `team_size` | Number of unique employees assigned |

#### `gold/top_performers.parquet` — Top Performer per Department
The highest-scoring employee in each department (excluding NULL scores).

| Column | Description |
|---|---|
| `department` | Department name |
| `name` | Employee full name |
| `salary` | Annual salary (USD) |
| `performance_score` | Score out of 5.0 |
| `hire_date` | Date joined the company |

---

## 🚀 How to Run

### Prerequisites

```bash
pip install pandas pyarrow
```

### Run the pipeline

```bash
cd pipeline2_python
python pipeline2_medallion.py
```

### Expected console output

```
============================================================
  DATA PIPELINE — MEDALLION ARCHITECTURE
  Python + Pandas
============================================================

🥉  BRONZE — Ingesting raw JSON files …
   employees   → 13 rows
   projects    → 9 rows
   assignments → 14 rows

🥈  SILVER — Cleaning & validating …
   ⚠  Dropped 1 row(s): null employee_id
   ⚠  Dropped 1 row(s): salary ≤ 0 or non-numeric
   ⚠  Dropped 1 row(s): invalid email
   employees   → 10 clean rows
   ...

🥇  GOLD — Building analytics tables …
   📊  Department Summary ...
   📊  Project Financials ...
   📊  Top Performer per Department ...

✅  Pipeline complete. Outputs written to ./output/
```

### Read the Gold outputs

```python
import pandas as pd

dept     = pd.read_parquet("output/gold/dept_summary.parquet")
projects = pd.read_parquet("output/gold/project_financials.parquet")
topstaff = pd.read_parquet("output/gold/top_performers.parquet")

print(dept)
```

---

## 📐 Layer Summary

```
RAW JSON FILES
     │
     ▼
┌──────────────────────────────────────┐
│  🥉 BRONZE                           │
│  pd.DataFrame from json.load()       │
│  + _ingested_at, _source_file cols   │
│  Saved as Parquet — no changes       │
└─────────────────┬────────────────────┘
                  │ dropna, type casting, validation, FK checks
                  ▼
┌──────────────────────────────────────┐
│  🥈 SILVER                           │
│  Clean DataFrames, typed columns     │
│  Bad rows logged and removed         │
│  Referential integrity enforced      │
│  Saved as Parquet                    │
└─────────────────┬────────────────────┘
                  │ groupby, merge, agg, derive metrics
                  ▼
┌──────────────────────────────────────┐
│  🥇 GOLD                             │
│  dept_summary.parquet                │
│  project_financials.parquet          │
│  top_performers.parquet              │
└──────────────────────────────────────┘
```

---

## 🔑 Key Pandas Methods Used

| Method | Where used |
|---|---|
| `pd.DataFrame()` | Bronze — JSON → DataFrame |
| `pd.to_datetime()` | Silver — parse date strings |
| `pd.to_numeric()` | Silver — cast salary, budget, hours |
| `df.dropna()` | Silver — remove null primary keys and dates |
| `df[condition]` | Silver — filter invalid rows |
| `df.merge()` | Gold — join employees, projects, assignments |
| `df.groupby().agg()` | Gold — aggregate metrics per group |
| `df.to_parquet()` | All layers — persist output |
| `pd.read_parquet()` | Reading any layer's output |
