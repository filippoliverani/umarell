# frozen_string_literal: true

require_relative 'offense'

module Umarell
  # One class, method or block that undercover says no spec fully ran, from its JSON
  class UndercoverWarning
    def initialize(warning)
      @warning = warning
    end

    def offenses
      file = @warning.fetch('file')
      lines.map { |line| Offense.new(tool: 'coverage', file:, line:, rule: 'uncovered', message:) }
    end

    private

    # The uncovered lines and branches. SimpleCov counts none in a file no spec loaded: there it is where the
    # code starts
    def lines
      counted = @warning.fetch('uncovered_lines') + branch_lines
      counted.empty? ? [@warning.fetch('first_line')] : counted
    end

    def branch_lines
      @warning.fetch('uncovered_branches').map { |branch| branch.fetch('line') }
    end

    # undercover gives the coverage as a fraction
    def message
      type, node, coverage = @warning.fetch_values('type', 'node', 'coverage')
      "#{type} #{node}, coverage: #{(coverage * 100).round(2)}%"
    end
  end
end
