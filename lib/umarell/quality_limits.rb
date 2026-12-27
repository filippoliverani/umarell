# frozen_string_literal: true

require_relative 'offense'
require_relative 'parsers'
require_relative 'qlty'

module Umarell
  # The size of the whole tree's smells, debt and complexity against the limits of .umarell.yml
  class QualityLimits
    # One measure of the tree and the limit it must stay within
    Reading = Data.define(:name, :value, :limit) do
      def passed?
        value > limit
      end

      def to_s
        "#{format(LABELS.fetch(name), NUMBER.call(value))}, the limit is #{NUMBER.call(limit)}"
      end

      # With the lower number the limit can come down to, when there is room
      def summary
        lower = MARGINS.fetch(name).call(value)
        lower < limit ? "#{self}. It can come down to #{NUMBER.call(lower)}." : to_s
      end

      def failure
        "#{self} (#{NUMBER.call((value - limit).round(1))} over)"
      end
    end

    LABELS = {
      smells: 'Smells: %s', debt_minutes: 'Technical debt: %s min',
      complexity_per_1000_lines: 'Complexity per 1,000 lines: %s'
    }.freeze
    # The limit a reading can come down to, with room for the next changes
    MARGINS = {
      smells: ->(value) { value + 10 },
      debt_minutes: ->(value) { (value * 1.05 / 10).ceil * 10 },
      complexity_per_1000_lines: ->(value) { (value * 1.02).round(1) }
    }.freeze
    # 17278 as 17,278 and 114.70 as 114.7
    NUMBER = lambda do |value|
      value.is_a?(Float) ? format('%.1f', value) : value.to_s.gsub(/(?<=\d)(?=(\d{3})+\z)/, ',')
    end
    NO_LINES = 'Qlty measured no lines: check exclude_patterns in .qlty/qlty.toml'
    HINT = 'umarell --changed --only smells lists the smells this branch added'

    def self.analysis(_tool, request, _paths)
      metrics, smells = %w[metrics smells].map { |command| Qlty.run(command, '--all', chdir: request.project) }
      totals = Parsers.qlty_metrics(metrics)
      return [Result.failure(NO_LINES)] if totals.fetch(:lines).zero?

      [new(readings(totals, Parsers.qlty_smells(smells)), request.config.limits).result]
    end

    def self.readings(totals, smells)
      complexity, lines = totals.values_at(:complexity, :lines)
      { smells: smells.size, debt_minutes: smells.sum(&:minutes),
        complexity_per_1000_lines: (1000.0 * complexity / lines).round(1) }
    end
    private_class_method :readings

    def initialize(readings, limits)
      @readings = limits.map { |name, limit| Reading.new(name, readings.fetch(name), limit) }
    end

    # One line per limit
    def summary
      @readings.map(&:summary)
    end

    # What to say about each passed limit, by its key
    def failures
      @failures ||= @readings.select(&:passed?).to_h { |reading| [reading.name, reading.failure] }
    end

    def result
      return Result.new(status: 0, stdout: "#{summary.join("\n")}\n") if failures.empty?

      lines = [*summary, 'Qlty limits exceeded:', *failures.values, HINT]
      Result.new(status: 1, stdout: "#{lines.join("\n")}\n", offenses:)
    end

    private

    def offenses
      failures.map { |name, message| Offense.new(tool: 'qlty', file: nil, line: nil, rule: name.to_s, message:) }
    end
  end
end
