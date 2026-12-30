# frozen_string_literal: true

require 'etc'
require 'pathname'
require 'shellwords'
require 'yaml'

module Umarell
  # How `umarell mutations` runs the specs of the project
  MutationSettings = Data.define(:command, :workers, :copy, :link, :env) do
    def self.parse(command: nil, **settings)
      new(command: command && Shellwords.split(command), **settings)
    end

    def initialize(command: nil, workers: nil, copy: [], link: [], env: {})
      super(command:, workers:, copy:, link:, env: env.to_h { |*pair| pair.map(&:to_s) })
    end

    # The settings whose command runs the specs of the suite: the project's own when it names one, else the
    # suite's, with what umarell adds to either
    def running(suite)
      with(command: [*(command || suite.command), *suite.options])
    end

    # Without a number of its own, a project gets half the cores. A Rails application gets one worker, because
    # workers that share a database can give wrong verdicts
    def workers_in(project)
      return workers if workers
      return 1 if File.directory?(File.join(project, 'app'))

      (Etc.nprocessors / 2).clamp(1, 8)
    end
  end

  # What .umarell.yml says about how umarell runs one tool
  ToolSettings = Data.define(:advisory, :optional, :cache, :arguments) do
    def self.parse(section)
      new(**section.except('limits').transform_keys(&:to_sym))
    end

    def initialize(**settings)
      super(advisory: true, optional: false, cache: false, arguments: [], **settings)
    end
  end

  # The settings a project commits in .umarell.yml, checked once here
  Config = Data.define(:limits, :mutations, :coverage_report, :tools) do
    def self.load(project)
      path = File.join(project, self::FILE)
      File.exist?(path) ? parse(YAML.safe_load_file(path) || {}) : new
    rescue Psych::Exception, SystemCallError => error
      refuse(error.message)
    end

    def self.parse(document)
      problem = self::SCHEMA.problem(document, 'the document')
      refuse(problem) if problem

      new(limits: document.fetch('qlty', {}).fetch('limits', {}).transform_keys(&:to_sym),
          mutations: MutationSettings.parse(**document.fetch('mutations', {}).transform_keys(&:to_sym)),
          tools: document.except('coverage', 'mutations').transform_values { |section| ToolSettings.parse(section) },
          **document.fetch('coverage', {}).transform_keys('report' => :coverage_report))
    end

    def self.refuse(problem)
      abort "umarell: #{self::FILE}: #{problem}"
    end

    def initialize(limits: {}, mutations: MutationSettings.new, coverage_report: 'coverage/coverage.json', tools: {})
      super
    end

    # The settings of the tool, the defaults when the project has none
    def tool(name) = tools.fetch(name) { ToolSettings.new }

    def mutations_of(suite)
      mutations.running(suite)
    end
  end

  # A mapping .umarell.yml may hold, with what each of its keys may be
  Section = Data.define(:keys) do
    # What is wrong with the value; nil when nothing is
    def problem(value, name)
      value.is_a?(Hash) ? first_problem(value) : "#{name} is not a mapping"
    end

    private

    def first_problem(pairs)
      pairs.filter_map { |key, value| problem_with(key, value) }.first
    end

    def problem_with(key, value)
      setting = keys[key]
      setting ? setting.problem(value, key) : "unknown key #{key}"
    end
  end

  # One value .umarell.yml may hold
  Setting = Data.define(:description, :check) do
    def self.flag = new('true or false', ->(value) { [true, false].include?(value) })

    def problem(value, name)
      "#{name} is not #{description}" unless check.call(value)
    end
  end

  Config::FILE = '.umarell.yml'
  Config::NUMBER = Setting.new('a number', ->(value) { value.is_a?(Numeric) })
  Config::PATHS = Setting.new('a list of paths inside the project', lambda do |value|
    value.is_a?(Array) && value.all? do |path|
      path.is_a?(String) && !Pathname(path).cleanpath.to_s.match?(%r{\A(/|\.\z|\.\./|\.\.\z)})
    end
  end)
  Config::COMMAND = Setting.new('a command', lambda do |value|
    value.is_a?(String) && Shellwords.split(value).any?
  rescue ArgumentError
    false
  end)
  # The keys each tool can have in .umarell.yml
  class Config
    # The tools that need a binary umarell does not install, in the order of the table
    EXTERNAL = %w[trufflehog shellcheck hadolint actionlint zizmor biome herb-lint npm-audit smells qlty jscpd].freeze
    # The tools umarell runs as one command, which can take more flags
    COMMANDS = %w[bundler-audit brakeman rubocop erb_lint reek trufflehog shellcheck hadolint actionlint zizmor biome
                  herb-lint npm-audit jscpd].freeze
    LIMITS = Section.new(keys: %w[smells debt_minutes complexity_per_1000_lines].to_h { |limit| [limit, NUMBER] })
    ARGUMENTS = Setting.new('a list of arguments', lambda do |value|
      value.is_a?(Array) && value.all? { |argument| argument.is_a?(String) && !argument.empty? }
    end)
    # By key: the tools that can have it, and what it may be
    KEYS = {
      'limits' => [%w[qlty], LIMITS],
      'advisory' => [%w[cassettes escapes], Setting.flag],
      'cache' => [%w[erb_lint], Setting.flag],
      'optional' => [EXTERNAL, Setting.flag],
      'arguments' => [COMMANDS, ARGUMENTS]
    }.freeze

    def self.tool_sections
      KEYS.values.flat_map(&:first).uniq.to_h { |tool| [tool, Section.new(keys: keys_of(tool))] }
    end

    def self.keys_of(tool)
      KEYS.select { |_key, (tools, _setting)| tools.include?(tool) }.transform_values(&:last)
    end
  end

  Config::SCHEMA = Section.new(
    keys: {
      **Config.tool_sections,
      'coverage' => Section.new(
        keys: { 'report' => Setting.new('a path', ->(value) { value.is_a?(String) && !value.strip.empty? }) }
      ),
      'mutations' => Section.new(
        keys: {
          'command' => Config::COMMAND,
          'workers' => Setting.new('a positive integer', ->(value) { value.is_a?(Integer) && value.positive? }),
          'copy' => Config::PATHS, 'link' => Config::PATHS,
          'env' => Setting.new('a mapping', ->(value) { value.is_a?(Hash) })
        }
      )
    }
  )
end
