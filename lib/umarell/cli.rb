# frozen_string_literal: true

require_relative 'arguments'
require_relative 'command'
require_relative 'outcome'
require_relative 'parsers'
require_relative 'reporters/json'
require_relative 'reporters/live'
require_relative 'reporters/quiet'
require_relative 'rubocop_defaults'
require_relative 'tool'

module Umarell
  TOOLS = [
    Tool.new(name: 'bundler-audit', options: %w[check --update], scope: :project,
             json_options: %w[--quiet --format json], parser: Parsers.method(:bundler_audit)),
    Tool.new(name: 'brakeman', options: %w[-w2 -q --no-pager --no-summary], scope: :rails_app,
             json_options: %w[-f json], parser: Parsers.method(:brakeman)),
    Tool.new(name: 'rubocop', options: %w[--force-exclusion --only-recognized-file-types],
             command_options: RubocopDefaults.method(:command_options), autofix_options: ['-a'],
             json_options: %w[--format json --no-display-cop-names], parser: Parsers.method(:rubocop)),
    Tool.new(name: 'erb_lint', options: ['--allow-no-files'], autofix_options: ['-a'],
             pattern: '*.html{+*,}.erb', json_options: %w[--format json], parser: Parsers.method(:erb_lint)),
    Tool.new(name: 'reek', options: ['--force-exclusion'], json_options: %w[--format json],
             parser: Parsers.method(:reek))
  ].freeze

  # The class responsible of handling command line logic
  class CLI
    def initialize(tools = TOOLS, arguments = Arguments.new)
      @tools = tools
      @arguments = arguments
    end

    # Entry point to start the application; returns the process exit status
    def run
      outcomes = analyze
      reporter.finish(outcomes)
      outcomes.map(&:state).include?(:failed) ? 1 : 0
    end

    private

    # One outcome per tool; none when only modified files were asked for and there are none
    def analyze
      return @tools.map { |tool| outcome_of(tool) } unless request.nothing_modified?

      puts 'umarell: no modified files' unless request.json?
      []
    end

    def outcome_of(tool)
      reason = tool.skip_reason(request)
      outcome = reason ? Outcome.skipped(tool, reason) : Outcome.run(tool, results_of(tool))
      reporter.report(outcome)
      outcome
    end

    def results_of(tool)
      tool.commands(request, request.captured? ? SilentCommand : Command).map(&:run)
    end

    def request
      @request ||= @arguments.parse
    end

    def reporter
      @reporter ||= reporter_class.new
    end

    def reporter_class
      return Reporters::Json if request.json?

      request.quiet? ? Reporters::Quiet : Reporters::Live
    end
  end
end
