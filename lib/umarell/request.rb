# frozen_string_literal: true

module Umarell
  # What one run was asked to analyze, and how
  Request = Data.define(:project, :files, :modified, :rails, :vendored, :autofix, :format, :quiet) do
    # The request for a project folder. A Rails application is detected the way Brakeman does it,
    # vendored gems by the folder Bundler installs them into in CI
    def self.for(project, **members)
      new(project:, rails: holds?(project, 'app'), vendored: holds?(project, 'vendor/bundle'), **members)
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
    alias_method :quiet?, :quiet

    def whole_project?
      files.empty? && !modified
    end

    # True when only modified files were asked for and there are none
    def nothing_modified?
      modified && files.empty?
    end

    def json?
      format == :json
    end

    # True when the tools' output is collected instead of going to the terminal
    def captured?
      quiet? || json?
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
    project: './', files: [], modified: false, rails: false, vendored: false, autofix: false, format: :text,
    quiet: false
  }.freeze
end
