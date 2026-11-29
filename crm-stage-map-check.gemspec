# frozen_string_literal: true

Gem::Specification.new do |s|
  s.name = 'crm-stage-map-check'
  s.version = '1.0.0'
  s.summary = 'Check a CRM stage mapping: unmapped records, conflicts and merges, from a CSV'
  s.description = 'Ruby CLI and library: from a CSV of record ids with an old stage and the new stage you assigned, list unmapped records, flag old stages that go to more than one new stage, and flag new stages fed by more than one old stage. It only counts and flags. Offline.'
  s.authors = ['OneGTMLab']
  s.homepage = 'https://www.onegtmlab.dev/tool-directory/compare/hubspot-vs-salesforce'
  s.license = 'MIT'
  s.required_ruby_version = '>= 2.7'
  s.files = Dir['lib/**/*.rb', 'bin/*', 'README.md', 'LICENSE']
  s.bindir = 'bin'
  s.executables = ['crm-stage-map-check']
  s.add_dependency 'csv'
  s.metadata = {
    'source_code_uri' => 'https://github.com/jaizendra-netizen/crm-stage-map-check'
  }
end
