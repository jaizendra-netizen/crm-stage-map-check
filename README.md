# crm-stage-map-check

Ruby command line tool and library. Give it a CSV with one row per CRM record: the record id, its old stage and the new stage you have assigned (empty if you have not mapped it yet). It lists the records that are not mapped yet, shows where each old stage goes, flags old stages that go to more than one new stage (conflict) and new stages that are fed by more than one old stage (merge), and prints totals. It only counts and flags: it does not know your stages and does not judge your plan.

Part of the [OneGTMLab](https://www.onegtmlab.dev) free GTM tools. Background on the idea: [HubSpot vs Salesforce](https://www.onegtmlab.dev/tool-directory/compare/hubspot-vs-salesforce).

## Install

```
gem install crm-stage-map-check
```

## Use

CSV columns: record_id, old_stage, new_stage. Stages are trimmed and compared ignoring upper and lower case, and the first spelling seen is shown. An empty new_stage means the record is not mapped yet. Output: rows, mapped, unmapped (the first 10 record ids with their old stage, then "and N more"); per old stage (sorted by records, highest first, then by name) the records and the new stages they went to with counts, marked "conflict" when the same old stage goes to more than one new stage (records with no new stage yet are not counted as a second target); per new stage (same sort) its records and how many different old stages feed it, marked "merge" when more than one; then totals for old stages, new stages, conflicts and merges. A conflict or a merge is a flag for you to look at, not an error in your plan: you may have split or combined stages on purpose. Option --strict exits 1 (after printing the report) when anything is unmapped or in conflict; without it the exit code is 0. Exit code 2 means the input could not be used. A missing file, a missing column, an empty record_id or old_stage (the row is named), a duplicate record_id, a bad option or a CSV with no rows stops the run with an error message.

```
$ ruby bin/crm-stage-map-check sample.csv
rows: 10
mapped: 7
unmapped: 3

unmapped records
  r7  (old stage Stage C)
  r8  (old stage Stage D)
  r9  (old stage Stage D)

per old stage
  Stage A: 3 records -> Stage X 2, Stage Y 1  conflict
  Stage B: 2 records -> Stage X 2
  Stage C: 2 records -> Stage Z 1, not mapped yet 1
  Stage D: 2 records -> not mapped yet 2
  Stage E: 1 record -> Stage Z 1

per new stage
  Stage X: 4 records from 2 old stages  merge
  Stage Z: 2 records from 2 old stages  merge
  Stage Y: 1 record from 1 old stage

old stages: 5
new stages: 3
conflicts: 1
merges: 2
```

## Test

```
ruby test/run.rb
```

Offline, no network calls, no dependencies beyond the language runtime. MIT licensed.
