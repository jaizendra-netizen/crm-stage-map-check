# frozen_string_literal: true

require 'open3'
require 'tmpdir'
require_relative '../lib/crm_stage_map_check'

$failures = 0
$count = 0

def check(name, expected, actual)
  $count += 1
  return if expected == actual

  $failures += 1
  warn "FAIL #{name}: expected #{expected.inspect}, got #{actual.inspect}"
end

def raises(name, pattern)
  $count += 1
  yield
  $failures += 1
  warn "FAIL #{name}: no error raised"
rescue ArgumentError => e
  return if e.message.match?(pattern)

  $failures += 1
  warn "FAIL #{name}: message #{e.message.inspect} does not match #{pattern.inspect}"
end

S = CrmStageMapCheck
ROOT = File.expand_path('..', __dir__)
BIN = File.join(ROOT, 'bin/crm-stage-map-check')
SAMPLE = File.join(ROOT, 'sample.csv')

# The README example, counted by hand: 10 rows, r7 r8 r9 have no new stage (3 unmapped, 7 mapped).
# Stage A: 3 records, X 2 and Y 1 (conflict). Stage B: 2, X 2. Stage C: 2, Z 1 and 1 unmapped. Stage D: 2 unmapped. Stage E: 1, Z 1.
# New stages: X 4 records from A and B (merge), Z 2 records from C and E (merge), Y 1 record from A.
rows = S.from_csv(File.read(SAMPLE))
res = S.analyze(rows)
check('rows', [10, 7, 3], [res[:rows], res[:mapped], res[:unmapped]])
check('unmapped list', [['r7', 'Stage C'], %w[r8 Stage\ D], %w[r9 Stage\ D]], res[:unmapped_list])
check('no more', 0, res[:unmapped_more])
check('old order', ['Stage A', 'Stage B', 'Stage C', 'Stage D', 'Stage E'], res[:old_stages].map { |o| o[:label] })
check('old records', [3, 2, 2, 2, 1], res[:old_stages].map { |o| o[:records] })
check('stage A goes to', [['Stage X', 2], ['Stage Y', 1]], res[:old_stages][0][:goes_to])
check('conflict flags', [true, false, false, false, false], res[:old_stages].map { |o| o[:conflict] })
check('stage C unmapped', 1, res[:old_stages][2][:unmapped])
check('new order', ['Stage X', 'Stage Z', 'Stage Y'], res[:new_stages].map { |n| n[:label] })
check('new records', [4, 2, 1], res[:new_stages].map { |n| n[:records] })
check('new old-stage counts', [2, 2, 1], res[:new_stages].map { |n| n[:old_stages] })
check('merge flags', [true, true, false], res[:new_stages].map { |n| n[:merge] })
check('totals', [5, 3, 1, 2], [res[:old_stages].size, res[:new_stages].size, res[:conflicts], res[:merges]])
check('strict fails', true, S.strict_failure?(res))
out = S.render(res)
check('render head', true, out.start_with?("rows: 10\nmapped: 7\nunmapped: 3\n"))
check('render conflict line', true, out.include?("  Stage A: 3 records -> Stage X 2, Stage Y 1  conflict\n"))
check('render merge line', true, out.include?("  Stage X: 4 records from 2 old stages  merge\n"))
check('render singular', true, out.include?("  Stage E: 1 record -> Stage Z 1\n"))

# Case-insensitive and trimmed grouping, first spelling displayed.
g = S.analyze(S.from_csv("record_id,old_stage,new_stage\n1, Open ,Won\n2,open,won\n3,OPEN,WON\n"))
check('one old stage', ['Open'], g[:old_stages].map { |o| o[:label] })
check('one new stage', [['Won', 3]], g[:new_stages].map { |n| [n[:label], n[:records]] })
check('clean mapping strict ok', false, S.strict_failure?(g))

# A whitespace-only new stage is not mapped yet.
w = S.analyze(S.from_csv("record_id,old_stage,new_stage\n1,A,   \n"))
check('blank new stage unmapped', 1, w[:unmapped])

# Unmapped list stops at 10 and says how many more.
many = "record_id,old_stage,new_stage\n" + (1..13).map { |i| "x#{i},A,\n" }.join
m = S.analyze(S.from_csv(many))
check('list limit', 10, m[:unmapped_list].size)
check('more count', 3, m[:unmapped_more])
check('more line', true, S.render(m).include?("  and 3 more\n"))

# Ties on records are ordered by name.
t = S.analyze(S.from_csv("record_id,old_stage,new_stage\n1,B,X\n2,A,X\n"))
check('tie by name', %w[A B], t[:old_stages].map { |o| o[:label] })

# Arguments.
check('parse path', ['f.csv', false], S.parse_args(['f.csv']))
check('parse strict', ['f.csv', true], S.parse_args(['--strict', 'f.csv']))
raises('no file', /no CSV file/) { S.parse_args(['--strict']) }
raises('unknown option', /unknown option --nope/) { S.parse_args(['f.csv', '--nope']) }
raises('two files', /unexpected extra argument/) { S.parse_args(%w[a.csv b.csv]) }

# Input errors.
raises('missing column', /missing column\(s\): new_stage/) { S.from_csv("record_id,old_stage\n1,A\n") }
raises('no rows', /no rows/) { S.from_csv("record_id,old_stage,new_stage\n") }
raises('empty old stage', /row 3: empty old_stage for record "2"/) { S.from_csv("record_id,old_stage,new_stage\n1,A,B\n2, ,B\n") }
raises('empty record id', /row 2: empty record_id/) { S.from_csv("record_id,old_stage,new_stage\n,A,B\n") }
raises('duplicate id', /row 3: duplicate record_id "1" \(first seen in row 2\)/) { S.from_csv("record_id,old_stage,new_stage\n1,A,B\n1,A,C\n") }

# Command line: exit codes.
o, _e, st = Open3.capture3(BIN, SAMPLE)
check('cli report exit 0', 0, st.exitstatus)
check('cli output matches render', out, o)
o, e, st = Open3.capture3(BIN, SAMPLE, '--strict')
check('cli strict exit 1', 1, st.exitstatus)
check('cli strict still prints report', out, o)
check('cli strict message', "strict: 3 unmapped, 1 conflict(s)\n", e)
_o, e, st = Open3.capture3(BIN, File.join(ROOT, 'nope.csv'))
check('cli missing file exit', 2, st.exitstatus)
check('cli missing file message', true, e.start_with?('error: No such file'))
_o, e, st = Open3.capture3(BIN, SAMPLE, '--nope')
check('cli bad option exit', 2, st.exitstatus)
check('cli bad option message', true, e.start_with?('error: unknown option --nope'))
Dir.mktmpdir do |dir|
  f = File.join(dir, 'c.csv')
  File.write(f, "record_id,old_stage,new_stage\n1,A,X\n2,B,X\n")
  _o, _e, st = Open3.capture3(BIN, f, '--strict')
  check('cli strict clean exit 0', 0, st.exitstatus)
  File.write(f, "record_id,old_stage\n1,A\n")
  _o, e, st = Open3.capture3(BIN, f)
  check('cli missing column exit', 2, st.exitstatus)
  check('cli missing column message', true, e.start_with?('error: missing column(s): new_stage'))
  File.write(f, "record_id,old_stage,new_stage\n1,,X\n")
  _o, e, st = Open3.capture3(BIN, f)
  check('cli empty old stage exit', 2, st.exitstatus)
  check('cli empty old stage message', true, e.start_with?('error: row 2: empty old_stage'))
  File.write(f, "record_id,old_stage,new_stage\n")
  _o, e, st = Open3.capture3(BIN, f)
  check('cli no rows exit', 2, st.exitstatus)
  check('cli no rows message', true, e.start_with?('error: no rows'))
end

puts "#{$count - $failures} of #{$count} checks passed"
exit($failures.zero? ? 0 : 1)
