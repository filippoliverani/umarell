# frozen_string_literal: true

require_relative 'config'
require_relative 'suggestion'

module Umarell
  # What one run was asked to analyze, and how
  Request = Data.define(
    :project, :files, :deleted, :selection, :base, :only, :except, :strict, :rails, :left_out, :autofix,
    :format, :quiet, :verbose, :config
  ) do
    # The request for a project folder. A Rails application is detected the way Brakeman does it
    def self.for(project, **members)
      new(project:, rails: holds?(project, 'app'), left_out: self::LEFT_OUT.select { |folder| holds?(project, folder) },
          config: Config.load(project), **members)
    end

    def self.holds?(project, folder)
      File.exist?(File.join(project, folder))
    end

    def initialize(**members)
      super(**self.class::DEFAULTS, **members)
    end

    alias_method :rails?, :rails
    alias_method :autofix?, :autofix
    alias_method :strict?, :strict

    def whole_project?
      files.empty? && selection == :project
    end

    # True when a selection of files was asked for and it holds nothing, neither a file to check nor a deleted file
    # whose absence a tool that works on the whole project could report
    def nothing_selected?
      files.empty? && selection != :project && deleted.empty?
    end

    def limits_deleted?
      deleted.include?(Config::FILE)
    end

    # True when --only and --except, or neither, leave the tool in the run
    def selects?(name)
      only.empty? ? !except.include?(name) : only.include?(name)
    end

    # What is wrong with --only and --except, given the names of the tools; nil when nothing is
    def filter_error(names)
      return '--only and --except cannot be used together' if only.any? && except.any?

      unknown = (only + except) - names
      "unknown tool: #{unknown.map { |name| name + Suggestion.for(name, names) }.join(', ')}" if unknown.any?
    end

    def json?
      format == :json
    end

    # True when the offenses are read from the tools' own JSON
    def parsed?
      format != :text
    end

    # The name of the reporter the run gets: -q and --verbose choose between the text ones only
    def reporting
      return format unless format == :text
      return :quiet if quiet

      verbose ? :verbose : :text
    end

    # The paths a file tool gets: the selected files it supports, or the project without the folders left out
    def paths(pattern)
      return [project] if whole_project? && left_out.empty?

      candidates.select do |path|
        File.directory?(path) || File.fnmatch?(pattern, path, File::FNM_EXTGLOB | File::FNM_DOTMATCH)
      end
    end

    # True for the absolute path of a file in a folder the project is handed over without
    def leaves_out?(path)
      left_out.any? { |folder| path.start_with?("#{File.expand_path(folder, project)}/") }
    end

    private

    def candidates
      whole_project? ? beside_left_out : files
    end

    # What sits in the project and beside each folder left out
    def beside_left_out
      parents = left_out.map { |folder| File.dirname(folder) }
      (entries_around(parents) - left_out).map { |path| File.join(project, path) }
    end

    # The entries of the project and of these folders of it. Hidden folders, . among them, are left out, hidden files
    # are not
    def entries_around(parents)
      entries = Dir.glob(['*', '.*', *parents.map { |parent| "#{parent}/*" }], base: project)
      (entries - parents).reject { |path| hidden_folder?(path) }
    end

    def hidden_folder?(path)
      path.start_with?('.') && File.directory?(File.join(project, path))
    end
  end

  # The folders of a project no file tool analyzes: the gems Bundler installs in CI, and the copies umarell mutations
  # keeps
  Request::LEFT_OUT = %w[vendor/bundle tmp/mutants].freeze
  Request::DEFAULTS = {
    project: './', files: [], deleted: [], selection: :project, base: nil, only: [], except: [], strict: false,
    rails: false, left_out: [], autofix: false, format: :text, quiet: false,
    verbose: false, config: Config.new
  }.freeze
end
