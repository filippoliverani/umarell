# frozen_string_literal: true

require_relative 'banner'
require_relative 'command'

module Umarell
  # What happened to one tool in a run: skipped for a reason, or run with these results
  Outcome = Data.define(:tool, :skip_reason, :results) do
    def self.skipped(tool, reason)
      new(tool:, skip_reason: reason, results: [])
    end

    # A tool that could not run, and why
    def self.failed(tool, reason)
      run(tool, [Result.failure(reason)])
    end

    def self.run(tool, results)
      new(tool:, skip_reason: nil, results:)
    end

    def name
      tool.name
    end

    def state
      return :skipped if skip_reason
      return :failed unless results.all?(&:success?)

      tool.advisory? && offenses.any? ? :advisory : :passed
    end

    # The line umarell prints for the tool, such as "erb_lint: skipped (no supported files)"
    def to_s
      skip_reason ? "#{name}: skipped (#{skip_reason})" : "#{name}: #{state}"
    end

    def offenses
      results.flat_map(&:offenses)
    end

    # What the tool printed
    def output
      results.map(&:output).join
    end

    # The tool's line, drawn for its state
    def line
      Banner.line(self, state)
    end

    # What a text run prints for the tool once it is done: its line, what it has to say and a blank line. Nothing
    # for a tool with nothing to say, which the summary lists like every other
    def transcript
      text = state == :failed ? failure_text : output
      text.empty? ? [] : [line, text, '']
    end

    # What a quiet run prints for the tool: its transcript when it failed or has advisory findings
    def digest
      %i[failed advisory].include?(state) ? transcript : []
    end

    # The tool's entry in the JSON document; output only when a failure left no offense to show
    def summary
      status = state
      return { name:, status: } unless status == :failed && offenses.empty?

      { name:, status:, output: failure_text }
    end

    private

    def failure_text
      text = output
      text.empty? ? "exited with status #{results.reject(&:success?).first.status} and printed nothing" : text
    end
  end
end
