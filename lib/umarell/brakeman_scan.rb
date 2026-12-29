# frozen_string_literal: true

require 'fileutils'
require 'json'

require_relative 'base_tree'
require_relative 'brakeman_inputs'
require_relative 'brakeman_report'
require_relative 'changes'
require_relative 'git'
require_relative 'parsers'
require_relative 'saved_report'
require_relative 'targets'
require_relative 'tool'
require_relative 'version'

module Umarell
  # What brakeman finds in the tree of the base, with the ignore file and the configuration that tree has
  class BrakemanBase
    # Brakeman's exit status for a folder that holds no application
    NO_APPLICATION = 4
    # Copies the lockfile git ignores into a tree that has none, so that its warnings do not all look new
    LOCK = lambda do |tree|
      lockfile = BrakemanInputs::LOCKFILE
      copy = File.join(tree, lockfile)
      FileUtils.cp(lockfile, copy) if BrakemanInputs.ignored_lockfile.any? && !File.exist?(copy)
    end

    def initialize(tool, request)
      @tool = tool
      @request = request
    end

    # The warnings among these that the base does not have. Without a base they are set aside, or the tool fails
    # under --strict. No scan when there is none to look up
    def lacking(warnings)
      return warnings if warnings.empty?

      warnings.since(report(warnings.versions))
              .noting("brakeman warnings in other files that #{changes.base_ref} does not have")
    rescue Git::Error => error
      raise if @request.strict?

      warnings.noting("brakeman warnings in other files not compared, #{error.message}").cleared
    end

    private

    # From an earlier run when nothing that decides it has changed
    def report(versions)
      base = changes.merge_base
      options = @tool.options + @tool.json_options
      saved = SavedReport.new([VERSION, *versions, *options, *BrakemanInputs.of(base)])
      saved.read || BaseTree.open(base) { |tree| report_on(tree, saved) }
    end

    def report_on(tree, saved)
      scan = scan_of(tree)
      return BrakemanReport.none if scan.status == NO_APPLICATION

      saved.keep(scan.stdout) { BrakemanInputs.complete?(tree) }
    rescue JSON::ParserError
      raise CommandFailed, scan
    end

    def scan_of(tree)
      LOCK.call(tree)
      @tool.command(@request.with(project: tree), [tree]).run
    end

    def changes
      @changes ||= Changes.new(@request.base)
    end
  end

  # Runs brakeman on the whole application. Under a selection of files it keeps the warnings those files take part
  # in, and the warnings anywhere else that the base does not have: what the change caused in other files
  class BrakemanScan
    # Brakeman's exit status when it found warnings and nothing else went wrong
    WARNINGS = 3

    def self.analysis(tool, request, paths)
      return Tool::COMMAND.call(tool, request, paths) if request.whole_project?

      request = request.with(format: :json)
      result = tool.command(request, paths).run
      [new(result, Targets.relative(request.files)).result(BrakemanBase.new(tool, request))]
    end

    def initialize(result, files)
      @result = result
      @files = files
    end

    # The command's own result when what it printed is not a brakeman report
    def result(base)
      selected, others = Parsers.brakeman_report(@result.stdout).split(@files)
      kept(selected + base.lacking(others))
    rescue JSON::ParserError, KeyError
      @result
    end

    private

    def kept(report)
      stdout = report.to_s
      @result.with(status: status(stdout), stdout:, stderr: @result.stderr + report.notes, offenses: report.offenses)
    end

    def status(stdout)
      status = @result.status
      status == WARNINGS && stdout.empty? ? 0 : status
    end
  end
end
