# Oklahoma Academic Achievement 2024–25

## Prioritization Note

I prioritized building a defensible model, resolving the source-file join for reliable weighting, and clearly documenting the limits of what the data can support.

I spent the available approximate time in this order:

* Data inspection and loading: 30 minutes
* dbt model and join resolution: 50 minutes
* Suppression analysis: 20 minutes
* Performance summary: 20 minutes

The model runs end-to-end and the suppression findings are complete.

The aggregation uses enrollment-weighted averaging as a proxy for tested-count weighting, documented below. With more time, I would add dbt quality tests for grain uniqueness and validate school-level aggregates against the district-level rollup rows I filtered out.

All numbers in this document can be verified by running the queries below against `oklahoma_schools.duckdb`. I used DBeaver to run and inspect the queries because it made it easier to review full result sets.

---

## 1. Data Preparation Notes

### Assessment file: key structural issues

* `EducationAgencyType` has three values: `School`, `District`, and `State`. I filtered to `School` only because district and state rows are rollups that would double-count students.
* Grades are zero-padded strings, such as `'03'` instead of `'3'`. This creates a silent join/filter risk if grades are treated as numbers.
* The file includes 24 subgroups per school, grade, and subject. I filtered to `ReportSubgroup = 'All'` for the full student population.
* `IndicatorValue` is Oklahoma's weighted ESSA accountability index, not percent proficient. I verified this empirically: Grade 4 ELA shows `Advanced + Proficient = 40`, but `IndicatorValue = 51.2`.
* The correct proficiency formula for this analysis is `Advanced + Proficient`.
* The four performance bands are mutually exclusive and sum to 100 per row.
* Suppression appears as `NULL` in both `Advanced` and `Proficient`.
* `IndicatorValue` is never null.
* Within the requested scope of grades 3–8 and `ReportSubgroup = 'All'`, there are zero suppressed rows.

### Enrollment file: key structural issues

* I used the worksheet `School Totals by Grade`.
* The enrollment file starts in wide format, with one column per grade, such as `GR 03` through `GR 08`.
* I unpivoted the enrollment data to long format in `load_to_duckdb.py` using `pd.melt()` before loading it into DuckDB.
* The enrollment district codes include a two-digit county prefix, such as `09I069`, while the assessment file separates this information into `CountyCode` and `DistrictCode`.
* I preserved the county code and joined enrollment to assessment using `county_code + district_code + school_code + grade`.
* This avoids false matches where the same district or site code appears in multiple counties.

---

## 2. dbt Model

### Grain

The final model is built at one row per school and subject.

### Scope

The model includes:

* Grades 3–8
* ELA and Mathematics
* School-level rows only
* `ReportSubgroup = 'All'`

### Aggregation approach

A simple average of grade-level percentages would weight an 8-student grade the same as a 120-student grade. To avoid that issue, I used enrollment-weighted averaging:

`pct_proficient_weighted = SUM(pct_proficient × enrolled_students) / SUM(enrolled_students)`

The assessment file does not provide tested student counts at this grain. Enrollment is the best available proxy, but it is still an approximation. Enrollment and tested count may differ in schools with high absenteeism, opt-outs, or other participation differences.

### Suppression flags

The model includes the following suppression flags:

* `has_suppression`: at least one grade row is suppressed
* `fully_suppressed`: all grade rows are suppressed
* `pct_grades_suppressed`: share of grade rows suppressed

All three flags show no suppression for every school-subject row in the requested grades 3–8 scope. They are included for completeness and to support the suppression analysis below.

---

## 3. Suppression Analysis

### How suppression works

Oklahoma withholds grade-level proficiency results when the number of students tested in a group is too small to report without risking individual identification.

In this file, suppression appears as `NULL` in both the `Advanced` and `Proficient` columns. Oklahoma still publishes `IndicatorValue` for suppressed rows, but the grade-level performance breakdown is hidden.

### Extent of suppression within model scope

Within the requested scope of grades 3–8 and `ReportSubgroup = 'All'`, there are zero suppressed rows.

```sql
SELECT
    COUNT(*) AS suppressed_rows
FROM main.stg_assessment
WHERE is_suppressed = true;
```

Expected result:

```text
0
```

### Suppression in the broader raw file

Suppression in the broader raw assessment file appears mostly in all-grade rollup rows rather than grades 3–8.

| Subject     | Grade | Suppressed Records | Affected Distinct School Entities |
| ----------- | ----: | -----------------: | --------------------------------: |
| Composite   |   All |                 71 |                                71 |
| ELA         |   All |                 76 |                                73 |
| ELA         |    HS |                  9 |                                 3 |
| History     |   All |                  3 |                                 3 |
| Mathematics |   All |                 76 |                                73 |
| Mathematics |    HS |                  9 |                                 3 |
| Science     |   All |                 38 |                                38 |

ELA has 76 suppressed all-grade records affecting 73 distinct school entities, and Mathematics has the same count. Other suppressed rollups also appear in Composite, Science, History, and high school rollup rows.

### The real completeness gap: partial grade coverage

Most Oklahoma schools do not serve all six grades from 3 to 8. This is structural rather than suppression, but it has a similar practical effect on the model output.

```sql
SELECT
    subject,
    COUNT(*) AS distinct_school_entities,
    SUM(CASE WHEN total_grade_rows = 6 THEN 1 ELSE 0 END) AS full_6_grade_coverage,
    SUM(CASE WHEN total_grade_rows < 6 THEN 1 ELSE 0 END) AS partial_grade_coverage,
    ROUND(
        100.0 * SUM(CASE WHEN total_grade_rows = 6 THEN 1 ELSE 0 END) / COUNT(*),
        1
    ) AS pct_full_coverage,
    ROUND(
        100.0 * SUM(CASE WHEN total_grade_rows < 6 THEN 1 ELSE 0 END) / COUNT(*),
        1
    ) AS pct_partial_coverage
FROM (
    SELECT
        full_code,
        subject,
        COUNT(DISTINCT grade) AS total_grade_rows
    FROM stg_assessment
    WHERE subject IN ('ELA', 'Mathematics')
    GROUP BY
        full_code,
        subject
) x
GROUP BY subject
ORDER BY subject;
```

Summary result:

* 1,032 total school-subject rows
* 45 full six-grade coverage rows
* 987 partial grade coverage rows
* 4.4% full coverage
* 95.6% partial coverage

### Recommendation

The data supports statewide directional conclusions reliably, including:

* Median proficiency
* Distribution shape
* ELA vs. Mathematics comparisons
* Broad performance patterns

However, it does not support simple school-level rankings without accounting for `total_grade_rows`.

For example, comparing a 3-grade elementary school to a 6-grade K–8 school using one proficiency average is not a fair comparison. A school with one low-performing cohort may look worse than a school with persistent low performance across all grades.

The answer also depends on the question:

* “What is the approximate statewide ELA proficiency picture?” is directionally answerable.
* “Which are the ten lowest-performing schools?” requires knowing whether those schools have one grade or six grades in the model.

---

## 4. Performance Summary

### Distribution summary for a non-technical audience

Most Oklahoma schools are clustered in a narrow, low range of proficiency. The typical school had roughly 1 in 4 students meeting the proficiency standard in both ELA and Mathematics.

A small number of schools perform much higher, but they are the exception rather than the pattern.

```sql
SELECT
    subject,
    ROUND(MIN(pct_proficient_weighted), 1) AS min,
    ROUND(
        PERCENTILE_CONT(0.25) WITHIN GROUP
        (ORDER BY pct_proficient_weighted),
        1
    ) AS p25,
    ROUND(
        PERCENTILE_CONT(0.50) WITHIN GROUP
        (ORDER BY pct_proficient_weighted),
        1
    ) AS median,
    ROUND(
        PERCENTILE_CONT(0.75) WITHIN GROUP
        (ORDER BY pct_proficient_weighted),
        1
    ) AS p75,
    ROUND(MAX(pct_proficient_weighted), 1) AS max,
    ROUND(AVG(pct_proficient_weighted), 1) AS mean
FROM school_subject_proficiency
GROUP BY subject;
```

| Subject     | Min |  P25 | Median |  P75 |  Max | Mean |
| ----------- | --: | ---: | -----: | ---: | ---: | ---: |
| ELA         | 0.0 | 16.2 |   23.9 | 32.4 | 73.0 | 25.0 |
| Mathematics | 0.0 | 15.6 |   26.6 | 38.9 | 76.0 | 28.1 |

### Bucketed distribution query

```sql
SELECT
    subject,
    CASE
        WHEN pct_proficient_weighted < 10 THEN '0-9%'
        WHEN pct_proficient_weighted < 20 THEN '10-19%'
        WHEN pct_proficient_weighted < 30 THEN '20-29%'
        WHEN pct_proficient_weighted < 40 THEN '30-39%'
        WHEN pct_proficient_weighted < 50 THEN '40-49%'
        WHEN pct_proficient_weighted < 60 THEN '50-59%'
        WHEN pct_proficient_weighted < 70 THEN '60-69%'
        ELSE '70%+'
    END AS proficiency_bucket,
    COUNT(*) AS school_count,
    ROUND(
        100.0 * COUNT(*) / SUM(COUNT(*)) OVER (PARTITION BY subject),
        1
    ) AS pct_of_schools
FROM school_subject_proficiency
WHERE subject IN ('ELA', 'Mathematics')
GROUP BY
    subject,
    proficiency_bucket
ORDER BY
    subject,
    proficiency_bucket;
```

### Interpretation

The bucketed distribution shows that most school-level results fall in the lower proficiency ranges.

In ELA, 68.8% of schools are below 30% proficiency:

* 10.8% are in the 0–9% range
* 26.0% are in the 10–19% range
* 32.0% are in the 20–29% range

Mathematics is slightly more spread out, but still low overall. In Mathematics, 58.1% of schools are below 30% proficiency:

* 12.1% are in the 0–9% range
* 22.7% are in the 10–19% range
* 23.3% are in the 20–29% range

The upper end of the distribution is thin:

* Only 3.7% of ELA schools are at or above 50% proficiency.
* Only 10.6% of Mathematics schools are at or above 50% proficiency.

The main takeaway is that low proficiency is not concentrated in a small number of outlier schools. Most schools are clustered below 30% proficiency, especially in ELA, which suggests a broad statewide performance challenge across the schools represented in this model.

### What I would show a non-technical audience

If I were walking a non-technical audience through these findings, I would show the bucketed distribution as a bar chart.

A bar chart would show that the distribution is pushed heavily toward the lower proficiency ranges, with a thin tail of higher-performing schools. This is more informative than a single average because it shows that low proficiency is widespread across the schools represented in this model, not concentrated in only a few outliers.

### Caveats

These results cover only grades 3–8 for the 2024–25 school year.

“Proficient” reflects Oklahoma’s state standard, so results should not be directly compared to other states.

Enrollment was used as a proxy for tested student count, so the weighted proficiency rates are approximate.

The model is useful for understanding statewide distribution, but school-to-school comparisons should account for grade span and school type.

---

## 5. AI Tool Usage

I used Claude for pipeline scaffolding, SQL logic, IndicatorValue formulation, and model structure.

One decision I made differently: Claude initially suggested using only the `Proficient` column as the proficiency rate for “percent proficient or above.” After verifying the data definition, I checked whether the four performance columns sum to 100 per row. They do, confirming that they are mutually exclusive bands. The correct formula is `Advanced + Proficient`.

One output I caught and fixed: Claude's initial join used the district code columns directly. I verified the actual key values in both files and found that the enrollment file prefixes district codes with a two-digit county code that the assessment file stores separately.

The join returned 0% matches until I identified and handled the county prefix. After the fix, the join match rate was 99.7%.

