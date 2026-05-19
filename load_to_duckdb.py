import pandas as pd
import duckdb

con = duckdb.connect(r"C:\Users\smith\okla_real\prep\oklahoma_schools.duckdb")

# ASSESSMENT
df = pd.read_csv(
    r"C:\Users\smith\okla_real\data\2025 - Academic Achievement.csv",
    low_memory=False
)
con.execute("DROP TABLE IF EXISTS raw_assessment")
con.execute("CREATE TABLE raw_assessment AS SELECT * FROM df")
print(f"raw_assessment: {len(df):,} rows loaded")

# ENROLLMENT 
df_enroll = pd.read_excel(
    r"C:\Users\smith\okla_real\data\ORR ALL Grids Oct 1 2024 SY2025_Format.xlsx",
    sheet_name="School Totals by Grade"
)

# Unpivot wide → long (one row per school + grade)
# WHY: assessment has 1 row per school+grade, enrollment has 1 column per grade
# We must match shapes before joining
grade_cols = ['GR 03','GR 04','GR 05','GR 06','GR 07','GR 08']

df_long = df_enroll.melt(
    id_vars=['District Code','School Code','School Name'],
    value_vars=grade_cols,
    var_name='grade_label',
    value_name='enrolled_students'
)
df_long['grade'] = (
    df_long['grade_label']
    .astype(str)
    .str.replace('GR ', '', regex=False)
    .str.zfill(2)
)
# Keep both the full enrollment district code and the parsed parts
# Example: "09I069" -> county_code = "09", district_code = "I069"
df_long['full_district_code'] = df_long['District Code'].astype(str).str.strip()

df_long['county_code'] = df_long['full_district_code'].str[:2]

df_long['district_code'] = (
    df_long['full_district_code']
    .str.extract(r'([A-Z]\d{3})$')[0]
)

df_long = df_long.drop(columns=['grade_label', 'District Code'])

df_long = df_long.rename(columns={
    'School Code': 'school_code',
    'School Name': 'school_name'
})

con.execute("DROP TABLE IF EXISTS raw_enrollment")
con.execute("CREATE TABLE raw_enrollment AS SELECT * FROM df_long")
print(f"raw_enrollment: {len(df_long):,} rows loaded (unpivoted)")

print("\nAll tables:")
print(con.execute("SHOW TABLES").df())
con.close()