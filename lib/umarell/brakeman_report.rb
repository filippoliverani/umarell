# frozen_string_literal: true

require_relative 'offense'

module Umarell
  # What brakeman found in an application, from its JSON
  class BrakemanReport
    # The files a warning goes through: its own, and those that render it
    PLACES = lambda do |warning|
      [warning.fetch('file'), *(warning['render_path'] || []).map { |step| step['file'] }]
    end

    # The report of a folder that holds no application
    def self.none = new('warnings' => [], 'errors' => [])

    def initialize(report)
      @report = report
    end

    def split(files)
      warnings.partition { |warning| files.intersect?(PLACES.call(warning)) }.map { |part| with(part) }
    end

    # The report with only the warnings the other one lacks. Brakeman's fingerprint leaves the line out, and a
    # warning the other has once accounts for one here
    def since(other)
      allowance = Hash.new(0).merge(other.fingerprints.tally)
      with(warnings.select { |warning| (allowance[warning.fetch('fingerprint')] -= 1).negative? })
    end

    def +(other)
      self.class.new(@report.merge('warnings' => warnings + other.warnings, 'notes' => notes + other.notes))
    end

    def noting(remark)
      empty? ? self : self.class.new(@report.merge('notes' => "umarell: #{remark}: #{warnings.size}\n"))
    end

    def cleared = with([])

    def empty? = warnings.empty?

    # False when brakeman could not read a file, which it may read the next time: a slow machine is enough
    def complete? = @report.fetch('errors').empty?

    # The brakeman and the Ruby that made the report
    def versions = @report.fetch('scan_info', {}).values_at('brakeman_version', 'ruby_version').map(&:to_s)

    def notes = @report.fetch('notes', '')

    def offenses
      warnings.map do |warning|
        file, line, rule, message = warning.fetch_values('file', 'line', 'check_name', 'message')
        Offense.new(tool: 'brakeman', file:, line:, rule:, message:)
      end
    end

    # One line per warning, then one per file brakeman could not read
    def to_s
      [*offenses, *@report.fetch('errors').map { |error| error.fetch('error') }].map { |line| "#{line}\n" }.join
    end

    protected

    def warnings = @report.fetch('warnings')

    def fingerprints = warnings.map { |warning| warning.fetch('fingerprint') }

    private

    def with(warnings) = self.class.new(@report.merge('warnings' => warnings))
  end
end
