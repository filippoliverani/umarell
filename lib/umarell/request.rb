# frozen_string_literal: true

require_relative 'config'
require_relative 'suggestion'

module Umarell
  # What one run was asked to analyze, and how
  Request = Data.define(
    :project, :files, :deleted, :selection, :base, :only, :except, :strict, :rails, :vendored, :autofix,
    :format, :quiet, :verbose, :config
  ) do
    # The request for a project folder. A Rails application is detected the way Brakeman does it,
    # vendored gems by the folder Bundler installs them into in CI
    def self.for(project, **members)
      new(project:, rails: holds?(project, 'app'), vendored: holds?(project, 'vendor/bundle'),
          config: Config.load(project), **members)
    end

    def self.holds?(project, folder)
      File.exist?(File.join(project, folder))
    end

    def initialize(**members)
      super(**self.class::DEFAULTS, **members)
    end

    alias_method :rails?, :rails
    alias_method :vendored?, :vendored
    alias_method :autofix?, :autofix
    alias_method :strict?, :strict

    def whole_project?
      files.empty? && selection == :project
    end

    # True when a selection of files was asked for and it holds nothing a tool can check
    def nothing_selected?
      files.empty? && selection != :project && !limits_deleted?
    end

    # True when the selection deleted .umarell.yml, the one deleted file a tool has something to say about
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

    # The paths a file tool gets: the selected files it supports, or the project without its vendored gems
    def paths(pattern)
      return [project] if whole_project? && !vendored?

      candidates.select do |path|
        File.directory?(path) || File.fnmatch?(pattern, path, File::FNM_EXTGLOB | File::FNM_DOTMATCH)
      end
    end

    private

    def candidates
      whole_project? ? beside_vendored_gems : files
    end

    # What sits in the project and in its vendor folder, except the gems; hidden entries are left out
    def beside_vendored_gems
      (Dir.glob('{*,vendor/*}', base: project) - %w[vendor vendor/bundle]).map { |path| File.join(project, path) }
    end
  end

  Request::DEFAULTS = {
    project: './', files: [], deleted: [], selection: :project, base: nil, only: [], except: [], strict: false,
    rails: false, vendored: false, autofix: false, format: :text, quiet: false,
    verbose: false, config: Config.new
  }.freeze
end
