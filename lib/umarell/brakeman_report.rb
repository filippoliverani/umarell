# frozen_string_literal: true

require_relative 'offense'

module Umarell
  # What brakeman found in an application, from its JSON
  class BrakemanReport
    def initialize(report)
      @report = report
    end

    def offenses
      @report.fetch('warnings').map do |warning|
        file, line, rule, message = warning.fetch_values('file', 'line', 'check_name', 'message')
        Offense.new(tool: 'brakeman', file:, line:, rule:, message:)
      end
    end
  end
end
