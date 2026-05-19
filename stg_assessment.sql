SELECT
    "FullCode"          AS full_code,
    "CountyCode"        AS county_code,
    "DistrictCode"      AS district_code,
    "SiteCode"          AS school_code,
    "SchoolName"        AS school_name,
    "GradeLevel"        AS grade,
    "IndicatorSubtype"  AS subject,
    "Advanced"          AS pct_advanced,
    "Proficient"        AS pct_proficient_level,
    "IndicatorValue"    AS indicator_value,

    ("Advanced" IS NULL OR "Proficient" is NULL) AS is_suppressed,

    CASE
        WHEN "Advanced" IS NULL OR "Proficient" IS NULL THEN NULL
        ELSE "Advanced" + "Proficient"
    END AS pct_proficient

FROM {{ source('raw', 'raw_assessment') }}

WHERE "EducationAgencyType" = 'School'
  AND "IndicatorSubtype" IN ('ELA', 'Mathematics')
  AND "GradeLevel" IN ('03','04','05','06','07','08')
  AND "ReportSubgroup" = 'All'