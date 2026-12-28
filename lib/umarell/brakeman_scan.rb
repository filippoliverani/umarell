# frozen_string_literal: true

require 'json'

require_relative 'parsers'
require_relative 'targets'
require_relative 'tool'

module Umarell
  # Runs brakeman on the whole application and, under a selection of files, keeps the warnings those files take part in:
  # a scan of the selected files alone misses the ones that cross files
  class BrakemanScan
    # Brakeman's exit status when it found warnings and nothing else went wrong
    WARNINGS = 3

    def self.analysis(tool, request, paths)
      return Tool::COMMAND.call(tool, request, paths) if request.whole_project?

      result = tool.command(request.with(format: :json), paths).run
      [new(result, Targets.relative(request.files)).result]
    end

    def initialize(result, files)
      @result = result
      @files = files
    end

    # The command's own result when what it printed is not a brakeman report
    def result
      report = Parsers.brakeman_report(@result.stdout).within(@files)
      stdout = report.to_s
      @result.with(status: status(stdout), stdout:, offenses: report.offenses)
    rescue JSON::ParserError, KeyError
      @result
    end

    private

    def status(stdout)
      status = @result.status
      status == WARNINGS && stdout.empty? ? 0 : status
    end
  end
end
