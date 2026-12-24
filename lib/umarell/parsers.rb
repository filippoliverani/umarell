# frozen_string_literal: true

require 'json'

require_relative 'offense'

module Umarell
  # Turns each tool's machine output into offenses
  module Parsers
    module_function

    def rubocop(output)
      JSON.parse(output).fetch('files').flat_map { |file| rubocop_file(file) }
    end

    def rubocop_file(file)
      file.fetch('offenses').reject { |offense| offense['corrected'] }.map do |offense|
        Offense.new(tool: 'rubocop', file: file.fetch('path'), line: offense.dig('location', 'line'),
                    rule: offense.fetch('cop_name'), message: offense.fetch('message'))
      end
    end

    def erb_lint(output)
      JSON.parse(output).fetch('files').flat_map { |file| erb_lint_file(file) }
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

    def brakeman(output)
      JSON.parse(output).fetch('warnings').map do |warning|
        Offense.new(tool: 'brakeman', file: warning.fetch('file'), line: warning.fetch('line'),
                    rule: warning.fetch('check_name'), message: warning.fetch('message'))
      end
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
