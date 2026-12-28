# frozen_string_literal: true

require 'digest'
require 'fileutils'
require 'yaml'

require_relative 'erb_lint_glob'

module Umarell
  # Where erb_lint keeps its results on a whole-project run. Its own key for a result covers the template and
  # .erb_lint.yml, so what else decides a result names the folder, and a change to it starts an empty one
  module ErbLintCache
    LINTERS = '{.erb_linters,.erb-linters}/**/*.rb'

    module_function

    # Only when .umarell.yml asks for it. None with -a, which erb_lint refuses, nor on a selection: a run drops
    # every result it did not need. None either when the folder cannot be made, where erb_lint would fail
    def options(request)
      return [] unless request.config.caching.include?('erb_lint') && request.whole_project? && !request.autofix?

      folder = File.join(home, 'umarell', 'erb_lint', fingerprint(request.project))
      FileUtils.mkdir_p(folder)
      ['--cache', '--cache-dir', folder]
    rescue SystemCallError, ArgumentError
      []
    end

    def home
      folder = ENV.fetch('XDG_CACHE_HOME', '')
      folder.empty? ? File.join(Dir.home, '.cache') : folder
    end

    def fingerprint(project)
      contents = inputs.flat_map { |path| [path, File.binread(path)] }
      Digest::SHA256.hexdigest([File.expand_path(project), Dir.pwd, RUBY_DESCRIPTION, *contents].map(&:b).join("\0"))
    end

    # The files besides the templates that decide what erb_lint finds
    def inputs
      lockfile = "#{ENV.fetch('BUNDLE_GEMFILE', 'Gemfile')}.lock"
      [lockfile, *ConfigFiles.new.from(ErbLintGlob.config), *Dir.glob(LINTERS)]
        .select { |path| File.file?(path) && File.readable?(path) }
    end
  end

  # A configuration file with every file it reaches: those it names, and those they name in turn
  class ConfigFiles
    # The keys of erb_lint and RuboCop that name a file to load
    KEYS = %w[inherit_from require config_file_path better_html_config].freeze
    # The files a document names under those keys, at any depth
    NAMED = lambda do |node|
      case node
      when Hash then node.flat_map { |key, value| KEYS.include?(key) ? Array(value).grep(String) : NAMED.call(value) }
      when Array then node.flat_map(&NAMED)
      else []
      end
    end
    # The same for a file. A Ruby file names none here, and is itself required without its extension
    NAMED_BY = lambda do |path|
      next [] if path.end_with?('.rb')

      names = NAMED.call(YAML.safe_load_file(path, permitted_classes: [Regexp, Symbol], aliases: true))
      names.flat_map { |name| [name, "#{name}.rb"] }
    rescue Psych::Exception, SystemCallError
      []
    end

    def initialize
      @paths = []
    end

    # Each once, in the order they are found
    def from(path)
      visit(File.expand_path(path)) if path
      @paths
    end

    private

    def visit(path)
      return if @paths.include?(path) || !File.file?(path)

      @paths << path
      NAMED_BY.call(path).each { |name| visit(File.expand_path(name, File.dirname(path))) }
    end
  end
end
