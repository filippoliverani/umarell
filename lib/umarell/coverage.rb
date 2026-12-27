# frozen_string_literal: true

require_relative 'changes'
require_relative 'command'
require_relative 'staging'

module Umarell
  # Checks the project's SimpleCov report for changed lines no spec ran
  module Coverage
    REPORT = 'coverage/coverage.json'
    NO_REPORT = "no #{REPORT}: run the specs with SimpleCov and undercover's formatter first".freeze
    # An edit to one of these after the specs ran makes the report stale, also in the folders undercover leaves out,
    # such as spec and config: it can change what the specs run
    SOURCES = %w[*.rb *.rake *.ru Rakefile].freeze

    module_function

    # The report is looked at before git's index is touched
    def analysis(tool, request, _paths)
      problem = report_problem(request)
      return [Result.failure(problem)] if problem

      result = undercover(request)
      [request.parsed? ? result.with(offenses: tool.offenses(result.stdout)) : result]
    end

    # Why the report proves nothing about the change; nil when it can
    def report_problem(request)
      return NO_REPORT unless File.file?(REPORT)

      newer, *others = newer_sources(request)
      "#{REPORT} is older than #{newer}#{" and #{others.size} more" if others.any?}: run the specs again" if newer
    end

    # The changed sources edited after the report was written
    def newer_sources(request)
      written = File.mtime(REPORT)
      changed(request).select { |path| source?(path) && File.mtime(path) > written }
    end

    # The changed files, all of them or those among the given paths
    def changed(request)
      Changes.new(request.base).files(*request.files)
    end

    def source?(path)
      name = File.basename(path)
      SOURCES.any? { |pattern| File.fnmatch?(pattern, name) }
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
