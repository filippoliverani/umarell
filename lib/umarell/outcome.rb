# frozen_string_literal: true

require_relative 'annotation'
require_relative 'banner'
require_relative 'command'

module Umarell
  # What happened to one tool in a run: skipped for a reason, or run with these results
  Outcome = Data.define(:tool, :skip_reason, :results, :seconds) do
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

    def initialize(seconds: 0.0, **members)
      super
    end

    def name
      tool.name
    end

    def state
      return :skipped if skip_reason
      return :failed unless results.all?(&:success?)

      tool.advisory? && offenses.any? ? :advisory : :passed
    end

    # The line umarell prints above what the tool has to say, such as "rubocop: failed in 1.5s"
    def to_s
      "#{name}: #{state} in #{Banner.seconds(seconds)}"
    end

    # The tool's row of the summary
    def cells
      [name, state.to_s, skip_reason || Banner.seconds(seconds)]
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
      Banner.heading(to_s, state)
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

    # What a GitHub run prints for the tool: its line and one annotation per offense, or its digest without any
    def annotated
      itemized(offenses.map { |offense| Annotation.new(level:, offense:).to_s })
    end

    # What a compact run prints for the tool: its line and one line per offense, or its digest without any
    def listed
      itemized(offenses.map(&:to_s))
    end

    # The tool's entry in the JSON document; seconds when it ran, output only when a failure left no offense to show
    def summary
      { name:, status: state, **timing, **failure }
    end

    private

    # The tool's line and these below it, or its digest without any
    def itemized(lines)
      lines.empty? ? digest : [line, *lines, '']
    end

    def level
      state == :failed ? 'error' : 'warning'
    end

    def timing
      skip_reason ? {} : { seconds: seconds.round(1) }
    end

    def failure
      state == :failed && offenses.empty? ? { output: failure_text } : {}
    end

    def failure_text
      text = output
      text.empty? ? "exited with status #{results.reject(&:success?).first.status} and printed nothing" : text
    end
  end
end
