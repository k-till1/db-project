"""Rule definition for the cleaning.

A rule is a check query returning (file_id, row_no, item, value), one row per
affected value. clean/run.py stores the rows in clean.finding and compares
their number with `expected` (apply, verify, backtrack).

Fields:
  stage      'raw'   runs on raw.* before the clean tables are built, format checks.
             'clean' runs on clean.* after they are built, consistency, dictionaries.
  problem    problem type
  criterion  quality criterion (accuracy, completeness, currency, consistency)
  action     standardize  format repair, applied in `applied_in` (sql/clean/<source>.sql)
             flag         recorded only, no value changed
             reconcile    duplicates resolved
             none         measurement only
  expected   count verified on the real files. A different count stops the pipeline.
  after_sql  standardize only: rows still non-standard in clean.* (should be 0)
  store      False: count only, no rows in clean.finding
"""
from collections import namedtuple

Rule = namedtuple("Rule", "rule_id source stage attribute problem criterion action "
                          "description sql expected applied_in after_sql store",
                  defaults=(None, None, True))

# For rules about groups of rows instead of one row.
NO_ROW = "NULL::INT AS file_id, NULL::INT AS row_no"
