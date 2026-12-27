# frozen_string_literal: true

require_relative 'changes'
require_relative 'command'
require_relative 'staging'

module Umarell
  # Checks the project's SimpleCov report for changed lines no spec ran
  module Coverage
    REPORT = 'coverage/coverage.json'
    NO_REPORT = "no #{REPORT}: run the specs with SimpleCov and undercover's formatter first".freeze

    module_function

    # The report is looked for before git's index is touched
    def analysis(tool, request, _paths)
      return [Result.failure(NO_REPORT)] unless File.file?(REPORT)

      result = undercover(request)
      [request.parsed? ? result.with(offenses: tool.offenses(result.stdout)) : result]
    end

    # undercover reads the diff of tracked files only
    def undercover(request)
      command = Command.new('undercover', arguments(request))
      Staging.with_new_files_staged(request.files) { command.run }
    end

    def arguments(request)
      files = request.files
      ['--compare', Changes.new(request.base).merge_base, '--simplecov', REPORT, '--no-hint',
       *(['--include-files', files.join(',')] if files.any?), *(%w[--format json] if request.parsed?)]
    end
  end
end
