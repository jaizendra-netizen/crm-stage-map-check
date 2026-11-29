# frozen_string_literal: true

require 'csv'

# Check a stage mapping you wrote for a CRM move: for every record, the old stage and the new stage you assigned.
# It counts and flags; it does not decide whether your mapping is right.
module CrmStageMapCheck
  Row = Struct.new(:record_id, :old_stage, :new_stage, :line, keyword_init: true)

  LIST_LIMIT = 10

  # Returns the rows; raises ArgumentError on bad input.
  def self.from_csv(text)
    table = CSV.parse(text.sub(/\A﻿/, ''), headers: true, header_converters: ->(h) { h.to_s.strip.downcase })
    missing = %w[record_id old_stage new_stage] - table.headers.compact
    raise ArgumentError, "missing column(s): #{missing.join(', ')}" unless missing.empty?
    raise ArgumentError, 'no rows in the CSV' if table.empty?

    seen = {}
    table.each_with_index.map do |r, i|
      line = i + 2
      id = r['record_id'].to_s.strip
      raise ArgumentError, "row #{line}: empty record_id" if id.empty?

      old = r['old_stage'].to_s.strip
      raise ArgumentError, "row #{line}: empty old_stage for record #{id.inspect}" if old.empty?
      raise ArgumentError, "row #{line}: duplicate record_id #{id.inspect} (first seen in row #{seen[id]})" if seen.key?(id)

      seen[id] = line
      nw = r['new_stage'].to_s.strip
      Row.new(record_id: id, old_stage: old, new_stage: nw.empty? ? nil : nw, line: line)
    end
  end

  # Stages are grouped trimmed and case-insensitive; the first spelling seen is displayed.
  def self.analyze(rows)
    olds = {}
    news = {}
    rows.each do |r|
      o = (olds[r.old_stage.downcase] ||= { label: r.old_stage, records: 0, targets: {}, unmapped: 0 })
      o[:records] += 1
      if r.new_stage.nil?
        o[:unmapped] += 1
        next
      end
      key = r.new_stage.downcase
      t = (o[:targets][key] ||= { label: r.new_stage, count: 0 })
      t[:count] += 1
      n = (news[key] ||= { label: r.new_stage, records: 0, from: [] })
      n[:records] += 1
      n[:from] << r.old_stage.downcase unless n[:from].include?(r.old_stage.downcase)
    end
    old_list = olds.values.map do |o|
      goes = o[:targets].values.sort_by { |t| [-t[:count], t[:label].downcase, t[:label]] }
      { label: o[:label], records: o[:records], unmapped: o[:unmapped], goes_to: goes.map { |t| [t[:label], t[:count]] },
        conflict: goes.size > 1 }
    end
    old_list.sort_by! { |o| [-o[:records], o[:label].downcase, o[:label]] }
    new_list = news.values.map { |n| { label: n[:label], records: n[:records], old_stages: n[:from].size, merge: n[:from].size > 1 } }
    new_list.sort_by! { |n| [-n[:records], n[:label].downcase, n[:label]] }
    unmapped = rows.select { |r| r.new_stage.nil? }
    { rows: rows.size, mapped: rows.size - unmapped.size, unmapped: unmapped.size,
      unmapped_list: unmapped.first(LIST_LIMIT).map { |r| [r.record_id, r.old_stage] },
      unmapped_more: [unmapped.size - LIST_LIMIT, 0].max,
      old_stages: old_list, new_stages: new_list,
      conflicts: old_list.count { |o| o[:conflict] }, merges: new_list.count { |n| n[:merge] } }
  end

  def self.plural(n, word)
    "#{n} #{word}#{n == 1 ? '' : 's'}"
  end

  def self.render(res)
    out = +"rows: #{res[:rows]}\nmapped: #{res[:mapped]}\nunmapped: #{res[:unmapped]}\n"
    unless res[:unmapped_list].empty?
      out << "\nunmapped records\n"
      res[:unmapped_list].each { |id, stage| out << "  #{id}  (old stage #{stage})\n" }
      out << "  and #{res[:unmapped_more]} more\n" if res[:unmapped_more].positive?
    end
    out << "\nper old stage\n"
    res[:old_stages].each do |o|
      parts = o[:goes_to].map { |label, n| "#{label} #{n}" }
      parts << "not mapped yet #{o[:unmapped]}" if o[:unmapped].positive?
      out << "  #{o[:label]}: #{plural(o[:records], 'record')} -> #{parts.join(', ')}#{o[:conflict] ? '  conflict' : ''}\n"
    end
    out << "\nper new stage\n"
    res[:new_stages].each do |n|
      out << "  #{n[:label]}: #{plural(n[:records], 'record')} from #{plural(n[:old_stages], 'old stage')}#{n[:merge] ? '  merge' : ''}\n"
    end
    out << "\nold stages: #{res[:old_stages].size}\nnew stages: #{res[:new_stages].size}\n"
    out << "conflicts: #{res[:conflicts]}\nmerges: #{res[:merges]}\n"
    out
  end

  # True when --strict should fail the run.
  def self.strict_failure?(res)
    res[:unmapped].positive? || res[:conflicts].positive?
  end

  # Returns [path, strict]; raises ArgumentError on bad input.
  def self.parse_args(argv)
    path = nil
    strict = false
    argv.each do |arg|
      case arg
      when '--strict' then strict = true
      when /\A-/ then raise ArgumentError, "unknown option #{arg}"
      else
        raise ArgumentError, "unexpected extra argument #{arg.inspect}" if path

        path = arg
      end
    end
    raise ArgumentError, 'no CSV file given' unless path

    [path, strict]
  end
end
