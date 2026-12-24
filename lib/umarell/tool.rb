# frozen_string_literal: true

require_relative 'command'

module Umarell
  # Everything umarell knows about one bundled tool
  Tool = Data.define(
    :name, :options, :command_options, :autofix_options, :json_options, :scope, :pattern, :parser
  ) do
    def initialize(name:, **row)
      super(**self.class::DEFAULTS, name:, **row)
    end

    # Why this tool does not run for the request; nil when it runs
    def skip_reason(request)
      return 'not a Rails application: no app folder' if scope == :rails_app && !request.rails?
      return 'runs only on the whole project' if scope != :files && !request.whole_project?

      'no supported files' if paths(request).empty?
    end

    # The command to run, in a list that is empty when the tool is skipped
    def commands(request, command_class = Command)
      return [] if skip_reason(request)

      [command_class.new(name, arguments(request) + paths(request), **command_options.call(request))]
    end

    def offenses(output)
      parser.call(output)
    rescue JSON::ParserError
      []
    end

    private

    def arguments(request)
      options + (request.autofix? ? autofix_options : []) + (request.json? ? json_options : [])
    end

    # What the tool is pointed at: the files it supports, or the project folder. A leading dash would make
    # the path an option
    def paths(request)
      paths = scope == :files ? request.paths(pattern) : [request.project]
      paths.map { |path| path.start_with?('-') ? "./#{path}" : path }
    end
  end

  Tool::DEFAULTS = {
    options: [], command_options: ->(_request) { {} }, autofix_options: [], json_options: [],
    scope: :files, pattern: '*', parser: ->(_output) { [] }
  }.freeze
end
