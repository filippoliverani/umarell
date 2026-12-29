# frozen_string_literal: true

require 'json'

require_relative 'brakeman_report'
require_relative 'herb_config'
require_relative 'new_clones'
require_relative 'npm_advisories'
require_relative 'offense'
require_relative 'undercover_warning'

module Umarell
  # Turns each tool's machine output into offenses
  module Parsers
    module_function

    def rubocop(output) = JSON.parse(output).fetch('files').flat_map { |file| rubocop_file(file) }

    def rubocop_file(file)
      file.fetch('offenses').reject { |offense| offense['corrected'] }.map do |offense|
        Offense.new(tool: 'rubocop', file: file.fetch('path'), line: offense.dig('location', 'line'),
                    rule: offense.fetch('cop_name'), message: offense.fetch('message'))
      end
    end

    # With its cache on, erb_lint prints text before the document
    def erb_lint(output)
      document = output.lines.drop_while { |line| !line.start_with?('{') }.join
      JSON.parse(document).fetch('files').flat_map { |file| erb_lint_file(file) }
    end

    def erb_lint_file(file)
      file.fetch('offenses').map do |offense|
        Offense.new(tool: 'erb_lint', file: file.fetch('path'), line: offense.dig('location', 'start_line'),
                    rule: offense.fetch('linter'), message: offense.fetch('message'))
      end
    end

    def reek(output)
      JSON.parse(output).map do |smell|
        Offense.new(tool: 'reek', file: smell.fetch('source'), line: smell.fetch('lines').first,
                    rule: smell.fetch('smell_type'), message: smell.values_at('context', 'message').join(' '))
      end
    end

    def brakeman(output) = brakeman_report(output).offenses

    def brakeman_report(output) = BrakemanReport.new(JSON.parse(output))

    # Offenses out of flat entries, given the entry's key for each member it names differently
    def findings(tool, entries, **keys)
      keys = { file: 'file', line: 'line', message: 'message', **keys }
      entries.map { |entry| Offense.new(tool:, **keys.keys.zip(entry.fetch_values(*keys.values)).to_h) }
    end

    # One JSON document per line
    def trufflehog(output)
      entries = output.lines.map { |line| JSON.parse(line) }
      entries.select { |entry| entry.key?('SourceMetadata') }.map { |finding| trufflehog_finding(finding) }
    end

    # The raw secret stays out of the offense
    def trufflehog_finding(finding)
      location = finding.dig('SourceMetadata', 'Data', 'Filesystem')
      verdict = finding.fetch('Verified') ? 'verified' : 'unverified'
      Offense.new(tool: 'trufflehog', file: location.fetch('file'), line: location['line'],
                  rule: finding.fetch('DetectorName'),
                  message: "#{verdict} secret: #{finding.fetch('DetectorDescription')}")
    end

    def shellcheck(output)
      findings('shellcheck', JSON.parse(output), rule: 'code').map { |offense| offense.with(rule: "SC#{offense.rule}") }
    end

    def hadolint(output) = findings('hadolint', JSON.parse(output), rule: 'code')

    def actionlint(output) = findings('actionlint', JSON.parse(output), file: 'filepath', rule: 'kind')

    def zizmor(output)
      findings = JSON.parse(output).reject { |finding| finding.fetch('ignored') }
      findings.map { |finding| zizmor_finding(finding) }
    end

    # zizmor counts rows from 0
    def zizmor_finding(finding)
      location = finding.fetch('locations').find { |candidate| candidate.dig('symbolic', 'kind') == 'Primary' }
      symbolic = location.fetch('symbolic')
      Offense.new(tool: 'zizmor', file: symbolic.dig('key', 'Local', 'verbatim_path'),
                  line: location.dig('concrete', 'location', 'start_point', 'row') + 1, rule: finding.fetch('ident'),
                  message: "#{finding.fetch('desc')}: #{symbolic.fetch('annotation')}")
    end

    def biome(output)
      JSON.parse(output).fetch('diagnostics').map do |diagnostic|
        Offense.new(tool: 'biome', file: diagnostic.dig('location', 'path'),
                    line: diagnostic.dig('location', 'range', 'start', 'line'),
                    rule: diagnostic.dig('code', 'value'), message: diagnostic.fetch('message'))
      end
    end

    def herb_lint(output) = HerbConfig.offenses(JSON.parse(output))

    def npm_audit(output) = NpmAdvisories.offenses(JSON.parse(output))

    def jscpd(output) = NewClones.offenses(JSON.parse(output))

    def reek_smells(output) = reek(output).map { |offense| Smell.of(offense.with(tool: 'smells')) }

    def qlty_smells(output)
      JSON.parse(output).map do |issue|
        smell = Smell.of(qlty_offense(issue), minutes: issue.fetch('effortMinutes'))
        issue.fetch('category') == 'CATEGORY_DUPLICATION' ? smell.repeated(places(issue['otherLocations'])) : smell
      end
    end

    def qlty_offense(issue)
      file, line = places([issue.fetch('location')]).first
      Offense.new(tool: 'smells', file:, line:, rule: issue.fetch('ruleKey'), message: issue.fetch('message'))
    end

    def places(locations) = locations.map { |location| [location.fetch('path'), location.dig('range', 'startLine')] }

    # The complexity and the lines of code of the whole tree
    def qlty_metrics(output)
      files = JSON.parse(output).fetch('stats').select { |stat| stat.fetch('kind') == 'COMPONENT_TYPE_FILE' }
      { complexity: total(files, 'complexity'), lines: total(files, 'codeLines') }
    end

    def total(files, measure) = files.sum { |file| file[measure].to_i }

    def undercover(output)
      JSON.parse(output).fetch('warnings').flat_map { |warning| UndercoverWarning.new(warning).offenses }
    end

    def bundler_audit(output)
      JSON.parse(output).fetch('results').map do |result|
        Offense.new(tool: 'bundler-audit', file: 'Gemfile.lock', line: nil, **bundler_audit_finding(result))
      end
    end

    def bundler_audit_finding(result)
      source = result['source']
      return { rule: 'insecure_source', message: "Insecure source URI: #{source}" } if source

      advisory = result.fetch('advisory')
      gem = result.fetch('gem').values_at('name', 'version').join(' ')
      { rule: advisory.fetch('id'), message: "#{gem}: #{advisory.fetch('title')}" }
    end
  end
end
