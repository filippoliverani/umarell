# frozen_string_literal: true

require 'json'

require_relative 'binary'
require_relative 'clock'
require_relative 'command'
require_relative 'git'
require_relative 'outcome'
require_relative 'targets'

module Umarell
  # Everything umarell knows about one bundled tool
  Tool = Data.define(
    :name, :options, :config_options, :command_options, :autofix_options, :json_options, :targets, :analysis,
    :parser, :advisory, :optional, :binary, :summary
  ) do
    def initialize(name:, **row)
      super(**self.class::DEFAULTS, name:, **row)
    end

    alias_method :advisory?, :advisory

    # The tool as the project's settings want it: an advisory one fails the run when they say so, an optional one
    # never does for want of its binary, and the arguments they give follow its own options
    def configured(config)
      settings = config.tool(name)
      with(advisory: advisory && settings.advisory, optional: settings.optional,
           options: options + settings.arguments)
    end

    # What happened to this tool for the request, and how long it took. The block takes what its analysis says about
    # its progress
    def run(request, &)
      started = Clock.now
      outcome(request, &).with(seconds: Clock.since(started))
    end

    # The tool's one command on these paths. A leading dash would make a path an option
    def command(request, paths)
      paths = paths.map { |path| path.start_with?('-') ? "./#{path}" : path }
      Command.new(program(request), arguments(request) + paths, **command_options.call(request))
    end

    def offenses(output)
      parser.call(output)
    rescue JSON::ParserError
      []
    end

    private

    # Skipped with nothing to check, run, or unable to run
    def outcome(request, &)
      attempt(request, &)
    rescue Git::Error, MissingBinary => error
      fails = request.strict? && !(optional && error.is_a?(MissingBinary))
      Outcome.public_send(fails ? :failed : :skipped, self, error.message)
    end

    def attempt(request, &)
      analyze(request, targets.call(request).checked.paths, &)
    rescue NothingToCheck => error
      Outcome.skipped(self, error.message)
    end

    def analyze(request, paths, &)
      program(request)
      Outcome.run(self, analysis.call(self, request, paths, &))
    rescue CommandFailed => error
      Outcome.run(self, [error.result])
    end

    # What the row runs: its binary, or the command its name is. Raises when the binary is missing
    def program(request)
      binary ? binary.program(request.project) : name
    end

    def arguments(request)
      options + config_options.call(request) + (request.autofix? ? autofix_options : []) +
        (request.parsed? ? json_options : [])
    end
  end

  # The analysis of a row that names none: its one command, with its offenses when they are read from its JSON
  Tool::COMMAND = lambda do |tool, request, paths|
    result = tool.command(request, paths).run
    [request.parsed? ? result.with(offenses: tool.offenses(result.stdout)) : result]
  end

  Tool::DEFAULTS = {
    options: [], config_options: ->(_request) { [] }, command_options: ->(_request) { {} }, autofix_options: [],
    json_options: [], targets: Targets.files, analysis: Tool::COMMAND, parser: ->(_output) { [] }, advisory: false,
    optional: false, binary: nil, summary: ''
  }.freeze
end
