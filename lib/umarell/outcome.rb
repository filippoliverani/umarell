# frozen_string_literal: true

module Umarell
  # What happened to one tool in a run: skipped for a reason, or run with these results
  Outcome = Data.define(:tool, :skip_reason, :results) do
    def self.skipped(tool, reason)
      new(tool:, skip_reason: reason, results: [])
    end

    def self.run(tool, results)
      new(tool:, skip_reason: nil, results:)
    end

    def name
      tool.name
    end

    def state
      return :skipped if skip_reason

      results.all?(&:success?) ? :passed : :failed
    end

    # The line umarell prints for the tool, such as "erb_lint: skipped (no supported files)"
    def to_s
      skip_reason ? "#{name}: skipped (#{skip_reason})" : "#{name}: #{state}"
    end

    def offenses
      results.flat_map { |result| tool.offenses(result.stdout) }
    end

    # What the failing commands printed
    def output
      failures.map(&:output).join
    end

    # The tool's entry in the JSON document; output only when a failure left no offense to show
    def summary
      status = state
      return { name:, status: } unless status == :failed && offenses.empty?

      { name:, status:, output: failure_text }
    end

    private

    def failures
      results.reject(&:success?)
    end

    def failure_text
      text = output
      text.empty? ? "exited with status #{failures.first.status} and printed nothing" : text
    end
  end
end
