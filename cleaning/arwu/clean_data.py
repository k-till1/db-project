from pathlib import Path
from zipfile import ZipFile
import pandas as pd

base = Path(__file__).resolve().parent
columns = ['name','code','logo','rank','region','region_code','region_ranking','score','indicator_Alumni','indicator_Award','indicator_HiCi','indicator_N&S','indicator_PUB','indicator_PCP','year']
files = list(base.glob('group24-academic_ranking.csv-scrambled*.csv'))
if len(files) != 1:
    raise ValueError('Expected exactly one scrambled CSV')
dirty = pd.read_csv(files[0], header=None, names=columns, dtype=str, keep_default_na=False, encoding='utf-8-sig')
headers = dirty.eq(pd.Series(columns,index=columns)).all(axis=1)
print('Repeated headers removed:', headers.sum())
dirty = dirty.loc[~headers].reset_index(drop=True)
with ZipFile(base / 'data.zip') as archive:
    frames = []
    for year in range(2004, 2025):
        with archive.open(f'data/csv/{year}.csv') as file:
            frame = pd.read_csv(file, dtype=str, keep_default_na=False)
        frame['year'] = str(year)
        frames.append(frame[columns])
reference = pd.concat(frames, ignore_index=True)
assert len(dirty) == len(reference), 'Row count mismatch'
assert dirty['code'].equals(reference['code']), 'University order mismatch'
# Guard against accidental row misalignment using other matching attributes.
assert dirty.eq(reference).sum(axis=1).min() >= 11, 'Review row alignment manually'
changes = []
clean = dirty.copy()
for column in columns:
    for i in dirty.index[dirty[column].ne(reference[column])]:
        old, new = dirty.at[i,column], reference.at[i,column]
        changes.append({'row':i+1,'code':reference.at[i,'code'],'year':reference.at[i,'year'],'attribute':column,'old_value':old,'new_value':new,'type':'missing' if old == '' else 'different'})
        clean.at[i,column] = new
log = pd.DataFrame(changes)
assert clean.equals(reference)
clean.to_csv(base/'academic_ranking_cleaned.csv',index=False)
log.to_csv(base/'cleaning_log.csv',index=False)
print('Rows:',len(clean),'Changed cells:',len(log))
print(log['type'].value_counts())
print(log['attribute'].value_counts())
print('Remaining empty cells:',clean.eq('').sum().to_dict())
print('Duplicate code/year rows:',clean.duplicated(['code','year']).sum())

# Standardize ranking intervals
final = clean.copy()

for column, prefix in [
    ("rank", "rank"),
    ("region_ranking", "region_rank")
]:
    bounds = final[column].str.split("-", n=1, expand=True)

    final[prefix + "_min"] = bounds[0]
    final[prefix + "_max"] = bounds[1].fillna(bounds[0])

# Represent missing values explicitly
final = final.replace(r"^\s*$", "NULL", regex=True)

# Export standardized dataset
final.to_csv(
    base / "academic_ranking_final_19_columns.csv",
    index=False
)

print("\nFinal standardized dataset:")
print("Rows:", len(final))
print("Columns:", len(final.columns))
print("NULL values:", final.eq("NULL").sum().sum())
