/*
GRAIN: one row per unique school + subject

School identity:
Uses full_code from the assessment file as the stable school key.
Enrollment join uses county_code + district_code + school_code + grade
to avoid false joins across counties.

Fallback:
If enrollment join fails for a grade, weight = 1.
This is documented as a limitation.

SUPPRESSION FLAGS:
  has_suppression          -> at least 1 grade suppressed
  fully_suppressed         -> all available grade rows suppressed
  pct_grades_suppressed    -> share of available grade rows suppressed
*/

{{ config(materialized='table') }}

WITH assessment AS (
    SELECT * FROM {{ ref('stg_assessment') }}
),

enrollment AS (
    SELECT * FROM {{ ref('stg_enrollment') }}
),

joined AS (
    SELECT
        a.full_code,
        a.county_code,
        a.district_code,
        a.school_code,
        a.school_name,
        a.subject,
        a.grade,
        a.pct_proficient,
        a.is_suppressed,
        e.enrolled_students
    FROM assessment a
    LEFT JOIN enrollment e
        ON  a.county_code   = e.county_code
        AND a.district_code = e.district_code
        AND a.school_code   = e.school_code
        AND a.grade         = e.grade
),

aggregated AS (
    SELECT
        full_code,
        county_code,
        district_code,
        school_code,
        school_name,
        subject,

        COUNT(DISTINCT grade) AS total_grade_rows,

        SUM(
            CASE WHEN is_suppressed THEN 1 ELSE 0 END
        ) AS suppressed_grade_count,

        ROUND(
            SUM(
                CASE
                    WHEN NOT is_suppressed
                    THEN pct_proficient * COALESCE(enrolled_students, 1)
                END
            )
            /
            NULLIF(
                SUM(
                    CASE
                        WHEN NOT is_suppressed
                        THEN COALESCE(enrolled_students, 1)
                    END
                ),
                0
            ),
            1
        ) AS pct_proficient_weighted

    FROM joined
    GROUP BY
        full_code,
        county_code,
        district_code,
        school_code,
        school_name,
        subject
)

SELECT
    *,
    suppressed_grade_count > 0 AS has_suppression,
    suppressed_grade_count = total_grade_rows AS fully_suppressed,
    ROUND(100.0 * suppressed_grade_count / total_grade_rows, 1) AS pct_grades_suppressed

FROM aggregated
ORDER BY school_name, subject