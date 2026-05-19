# Oklahoma Academic Achievement Pipeline

## Overview

This project builds a school/subject grain model of Oklahoma academic proficiency for the 2024–25 school year using DuckDB and dbt.

The final model focuses on:

* Grades 3–8
* ELA and Mathematics
* School-level rows only
* `ReportSubgroup = 'All'`
* Enrollment-weighted proficiency across grades

The project also includes a suppression analysis and a non-technical performance summary.

---

## Environment

Built and tested on Windows using:

* Anaconda
* Python 3.11
* DuckDB
* dbt-duckdb
* pandas
* openpyxl

---

## Included Files

```text
okla_pipeline/
├── README.md
├── analysis.md
├── oklahoma_schools.duckdb
├── prep/
│   └── load_to_duckdb.py
├── okla_dbt/
│   ├── dbt_project.yml
│   └── models/
│       ├── staging/
│       │   ├── schema.yml
│       │   ├── stg_assessment.sql
│       │   └── stg_enrollment.sql
│       └── marts/
│           └── school_subject_proficiency.sql
```

---

## Quick Review

The DuckDB database is included in the submission, so reviewers do not need to rerun the Python script to inspect the final output.

Open `oklahoma_schools.duckdb` in DBeaver or the DuckDB CLI and query:

```sql
SELECT *
FROM school_subject_proficiency
LIMIT 20;
```

The main final table is:

```text
school_subject_proficiency
```

---

## Rebuild Instructions

These steps are only needed if you want to rebuild the database from the raw source files.

### 1. Create environment

```bash
conda create -n okla_pipeline python=3.11 -y
conda activate okla_pipeline
pip install dbt-duckdb pandas openpyxl duckdb
```

### 2. Place source files in the data folder

```text
data/
├── 2025 - Academic Achievement.csv
└── ORR ALL Grids Oct 1 2024 SY2025_Format.xlsx
```

### 3. Load raw data into DuckDB

```bash
python prep/load_to_duckdb.py
```

This creates:

* `raw_assessment`
* `raw_enrollment`

### 4. Run dbt models

```bash
cd okla_dbt
dbt run
```

This creates the final model:

* `school_subject_proficiency`

---

## dbt Profile Setup

Create or update the dbt profile at:

```text
C:\Users\YourName\.dbt\profiles.yml
```

Example:

```yaml
okla_dbt:
  target: dev
  outputs:
    dev:
      type: duckdb
      path: C:/Users/YourName/Documents/okla_pipeline/oklahoma_schools.duckdb
```

Run:

```bash
dbt debug
```

to confirm the connection.

---

## Notes

The included DuckDB file allows the final model to be reviewed directly.

The Python loading script and dbt models are included for reproducibility.

Additional analysis queries and findings are included in `analysis.md`.

