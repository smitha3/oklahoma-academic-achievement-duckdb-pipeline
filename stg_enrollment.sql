/*
Enrollment is already unpivoted in the load script.
This model just cleans it for joining.

Join key:
county_code + district_code + school_code + grade

Why:
Example: 09I069 = county 09 + district I069.
*/

SELECT
    county_code,
    district_code,
    full_district_code,
    school_code,
    school_name,
    grade,
    enrolled_students
FROM {{ source('raw', 'raw_enrollment') }}
WHERE enrolled_students IS NOT NULL
  AND enrolled_students > 0
  AND grade IN ('03','04','05','06','07','08')