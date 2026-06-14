"""
============================================================
  DATA PIPELINE DEMO — PIPELINE 2: Python + Pandas
  Architecture: Medallion (Bronze → Silver → Gold)
  Data: employees.json | projects.json | assignments.json
============================================================
"""

import json
import os
import pandas as pd
from datetime import datetime

# ── Paths ─────────────────────────────────────────────────────
BASE_DIR      = os.path.dirname(os.path.abspath(__file__))
DATA_DIR      = os.path.join(BASE_DIR, "CorporateData")
BRONZE_DIR    = os.path.join(BASE_DIR, "MedallionArch", "bronze")
SILVER_DIR    = os.path.join(BASE_DIR, "MedallionArch", "silver")
GOLD_DIR      = os.path.join(BASE_DIR, "MedallionArch", "gold")

for d in [BRONZE_DIR, SILVER_DIR, GOLD_DIR]:
    os.makedirs(d, exist_ok=True)

print("=" * 60)
print("  DATA PIPELINE — MEDALLION ARCHITECTURE")
print("  Python + Pandas")
print("=" * 60)


# ══════════════════════════════════════════════════════════════
# 🥉 BRONZE LAYER — Raw Ingestion
#    Read JSON as-is. No transformations. Stamp with load time.
# ══════════════════════════════════════════════════════════════
print("\n🥉  BRONZE — Ingesting raw JSON files …")

def ingest_json(filename: str) -> pd.DataFrame:
    """Load a JSON file into a DataFrame and add ingestion metadata."""
    path = os.path.join(DATA_DIR, filename)
    with open(path, "r") as f:
        records = json.load(f)
    df = pd.DataFrame(records)
    df["_ingested_at"] = datetime.now().isoformat()
    df["_source_file"] = filename
    return df

bronze_employees    = ingest_json("employees.json")
bronze_projects     = ingest_json("projects.json")
bronze_assignments  = ingest_json("assignments.json")

# Persist bronze (Parquet keeps all original dtypes faithfully)
bronze_employees.to_parquet(os.path.join(BRONZE_DIR, "employees.parquet"),    index=False)
bronze_projects.to_parquet(os.path.join(BRONZE_DIR, "projects.parquet"),      index=False)
bronze_assignments.to_parquet(os.path.join(BRONZE_DIR, "assignments.parquet"),index=False)

print(f"   employees   → {len(bronze_employees)} rows  (incl. 1 null-ID, 1 bad-salary, 1 bad-email)")
print(f"   projects    → {len(bronze_projects)} rows  (incl. 1 null-ID, 1 negative-budget, 1 bad-date)")
print(f"   assignments → {len(bronze_assignments)} rows (incl. 1 null-ID, 1 bad-hours, 2 orphan FKs)")


# ══════════════════════════════════════════════════════════════
# 🥈 SILVER LAYER — Cleansed & Validated
#    Cast types • handle NULLs • reject bad rows • enforce FKs
# ══════════════════════════════════════════════════════════════
print("\n🥈  SILVER — Cleaning & validating …")

# ── Helpers ──────────────────────────────────────────────────
def log_drop(reason: str, df_before: int, df_after: pd.DataFrame) -> None:
    dropped = df_before - len(df_after)
    if dropped:
        print(f"   ⚠  Dropped {dropped} row(s): {reason}")

def is_valid_email(email) -> bool:
    return isinstance(email, str) and "@" in email and "." in email.split("@")[-1]

# ── Silver Employees ─────────────────────────────────────────
df = bronze_employees.copy()
n  = len(df)

# 1. Drop rows with null primary key
df = df.dropna(subset=["employee_id"])
log_drop("null employee_id", n, df); n = len(df)

# 2. Cast salary to numeric, drop rows where salary ≤ 0
df["salary"] = pd.to_numeric(df["salary"], errors="coerce")
df = df[df["salary"] > 0]
log_drop("salary ≤ 0 or non-numeric", n, df); n = len(df)

# 3. Validate email format
df = df[df["email"].apply(is_valid_email)]
log_drop("invalid email", n, df); n = len(df)

# 4. Cast dates
df["hire_date"] = pd.to_datetime(df["hire_date"], errors="coerce")
df = df.dropna(subset=["hire_date"])
log_drop("unparseable hire_date", n, df); n = len(df)

# 5. performance_score — keep NaN (nullable, will be handled in Gold)
df["performance_score"] = pd.to_numeric(df["performance_score"], errors="coerce")

# 6. Tidy up
df = df.drop(columns=["_ingested_at", "_source_file"])
silver_employees = df.reset_index(drop=True)
print(f"   employees   → {len(silver_employees)} clean rows")

# ── Silver Projects ───────────────────────────────────────────
df = bronze_projects.copy()
n  = len(df)

df = df.dropna(subset=["project_id"])
log_drop("null project_id", n, df); n = len(df)

df["budget"] = pd.to_numeric(df["budget"], errors="coerce")
df = df[df["budget"] > 0]
log_drop("budget ≤ 0", n, df); n = len(df)

df["start_date"] = pd.to_datetime(df["start_date"], errors="coerce")
df["end_date"]   = pd.to_datetime(df["end_date"],   errors="coerce")
df = df.dropna(subset=["start_date", "end_date"])
log_drop("unparseable dates", n, df); n = len(df)

# Reject projects where end_date is before start_date
df = df[df["end_date"] >= df["start_date"]]
log_drop("end_date before start_date", n, df); n = len(df)

valid_statuses = {"active", "completed", "on_hold", "cancelled"}
df = df[df["status"].isin(valid_statuses)]
log_drop("unknown status", n, df); n = len(df)

df = df.drop(columns=["_ingested_at", "_source_file"])
silver_projects = df.reset_index(drop=True)
print(f"   projects    → {len(silver_projects)} clean rows")

# ── Silver Assignments ────────────────────────────────────────
df = bronze_assignments.copy()
n  = len(df)

df = df.dropna(subset=["assignment_id"])
log_drop("null assignment_id", n, df); n = len(df)

df["hours_allocated"] = pd.to_numeric(df["hours_allocated"], errors="coerce")
df = df[df["hours_allocated"] > 0]
log_drop("hours_allocated ≤ 0", n, df); n = len(df)

# Enforce referential integrity (FK → silver tables)
valid_emp_ids  = set(silver_employees["employee_id"])
valid_proj_ids = set(silver_projects["project_id"])

df = df[df["employee_id"].isin(valid_emp_ids)]
log_drop("employee_id not in silver_employees (orphan FK)", n, df); n = len(df)

df = df[df["project_id"].isin(valid_proj_ids)]
log_drop("project_id not in silver_projects (orphan FK)", n, df); n = len(df)

df["start_date"] = pd.to_datetime(df["start_date"], errors="coerce")
df["end_date"]   = pd.to_datetime(df["end_date"],   errors="coerce")

df = df.drop(columns=["_ingested_at", "_source_file"])
silver_assignments = df.reset_index(drop=True)
print(f"   assignments → {len(silver_assignments)} clean rows")

# Persist Silver
silver_employees.to_parquet(os.path.join(SILVER_DIR,  "employees.parquet"),    index=False)
silver_projects.to_parquet(os.path.join(SILVER_DIR,   "projects.parquet"),     index=False)
silver_assignments.to_parquet(os.path.join(SILVER_DIR,"assignments.parquet"),  index=False)


# ══════════════════════════════════════════════════════════════
# 🥇 GOLD LAYER — Business-Ready Analytics
#    Denormalised, aggregated DataFrames for reporting
# ══════════════════════════════════════════════════════════════
print("\n🥇  GOLD — Building analytics tables …")

# ── Gold 1: Department Headcount & Average Salary ────────────
gold_dept_summary = (
    silver_employees[silver_employees["is_active"] == True]
    .groupby("department")
    .agg(
        headcount          = ("employee_id",       "count"),
        avg_salary         = ("salary",            "mean"),
        avg_perf_score     = ("performance_score", "mean"),
    )
    .round({"avg_salary": 2, "avg_perf_score": 2})
    .reset_index()
    .sort_values("avg_salary", ascending=False)
)
gold_dept_summary.to_parquet(os.path.join(GOLD_DIR, "dept_summary.parquet"), index=False)
print("\n   📊  Department Summary (active employees):")
print(gold_dept_summary.to_string(index=False))

# ── Gold 2: Project Budget Utilisation (hours × avg hourly rate)
# Derive an hourly rate: salary / 2080 working hours per year
emp_with_rate = silver_employees[["employee_id", "salary"]].copy()
emp_with_rate["hourly_rate"] = emp_with_rate["salary"] / 2080

assign_enriched = (
    silver_assignments
    .merge(emp_with_rate,      on="employee_id",  how="left")
    .merge(silver_projects[["project_id", "project_name", "budget", "status"]],
           on="project_id", how="left")
)
assign_enriched["estimated_cost"] = (
    assign_enriched["hours_allocated"] * assign_enriched["hourly_rate"]
)

gold_project_financials = (
    assign_enriched
    .groupby(["project_id", "project_name", "status", "budget"])
    .agg(
        total_hours         = ("hours_allocated", "sum"),
        estimated_cost      = ("estimated_cost",  "sum"),
        team_size           = ("employee_id",      "nunique"),
    )
    .round({"estimated_cost": 2})
    .reset_index()
)
gold_project_financials["budget_utilisation_pct"] = (
    gold_project_financials["estimated_cost"]
    / gold_project_financials["budget"] * 100
).round(1)

gold_project_financials.to_parquet(
    os.path.join(GOLD_DIR, "project_financials.parquet"), index=False
)
print("\n   📊  Project Financials:")
print(gold_project_financials[
    ["project_name", "status", "budget", "estimated_cost",
     "budget_utilisation_pct", "team_size"]
].to_string(index=False))

# ── Gold 3: Top Performers per Department ────────────────────
gold_top_performers = (
    silver_employees
    .dropna(subset=["performance_score"])
    .sort_values(["department", "performance_score"], ascending=[True, False])
    .groupby("department")
    .head(1)
    [["department", "name", "salary", "performance_score", "hire_date"]]
    .reset_index(drop=True)
)
gold_top_performers.to_parquet(
    os.path.join(GOLD_DIR, "top_performers.parquet"), index=False
)
print("\n   📊  Top Performer per Department:")
print(gold_top_performers.to_string(index=False))


# ══════════════════════════════════════════════════════════════
# 📋 PIPELINE SUMMARY
# ══════════════════════════════════════════════════════════════
print("\n" + "=" * 60)
print("  PIPELINE SUMMARY")
print("=" * 60)

layers = {
    "Bronze": {
        "employees":   len(bronze_employees),
        "projects":    len(bronze_projects),
        "assignments": len(bronze_assignments),
    },
    "Silver": {
        "employees":   len(silver_employees),
        "projects":    len(silver_projects),
        "assignments": len(silver_assignments),
    },
    "Gold": {
        "dept_summary":          len(gold_dept_summary),
        "project_financials":    len(gold_project_financials),
        "top_performers":        len(gold_top_performers),
    },
}
for layer, tables in layers.items():
    print(f"\n  {'🥉' if layer=='Bronze' else '🥈' if layer=='Silver' else '🥇'} {layer}")
    for table, count in tables.items():
        print(f"     {table:<25} {count} rows")

print("\n✅  Pipeline complete. Outputs written to ./MedallionArch/\n")
