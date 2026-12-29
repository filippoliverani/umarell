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

  # The settings a project commits in .umarell.yml, checked once here
  Config = Data.define(:limits, :mutations, :failing, :coverage_report, :caching) do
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
          failing: tools_with(document, 'advisory', false), caching: tools_with(document, 'cache', true),
          **document.fetch('coverage', {}).transform_keys('report' => :coverage_report))
    end

    def self.tools_with(document, key, value)
      document.select { |_tool, section| section[key] == value }.keys
    end

    def self.refuse(problem)
      abort "umarell: #{self::FILE}: #{problem}"
    end

    def initialize(limits: {}, mutations: MutationSettings.new, failing: [], coverage_report: 'coverage/coverage.json',
                   caching: [])
      super
    end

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
  Config::SCHEMA = Section.new(
    keys: {
      'qlty' => Section.new(
        keys: { 'limits' => Section.new(
          keys: %w[smells debt_minutes complexity_per_1000_lines].to_h { |limit| [limit, Config::NUMBER] }
        ) }
      ),
      'cassettes' => Section.new(keys: { 'advisory' => Setting.flag }),
      'escapes' => Section.new(keys: { 'advisory' => Setting.flag }),
      'erb_lint' => Section.new(keys: { 'cache' => Setting.flag }),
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
