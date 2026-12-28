# frozen_string_literal: true

require_relative 'offense'

module Umarell
  # What brakeman found in an application, from its JSON
  class BrakemanReport
    # The files a warning goes through: its own, and those that render it
    PLACES = lambda do |warning|
      [warning.fetch('file'), *(warning['render_path'] || []).map { |step| step['file'] }]
    end

    def initialize(report)
      @report = report
    end

    # The report with only the warnings these files take part in
    def within(files)
      warnings = @report.fetch('warnings').select { |warning| files.intersect?(PLACES.call(warning)) }
      self.class.new(@report.merge('warnings' => warnings))
    end

    def offenses
      @report.fetch('warnings').map do |warning|
        file, line, rule, message = warning.fetch_values('file', 'line', 'check_name', 'message')
        Offense.new(tool: 'brakeman', file:, line:, rule:, message:)
      end
    end

    # One line per warning, then one per file brakeman could not read
    def to_s
      [*offenses, *@report.fetch('errors').map { |error| error.fetch('error') }].map { |line| "#{line}\n" }.join
    end
  end
end
