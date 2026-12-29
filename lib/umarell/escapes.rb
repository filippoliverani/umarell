# frozen_string_literal: true

require 'yaml'

require_relative 'changes'
require_relative 'command'
require_relative 'config'
require_relative 'git'
require_relative 'line_changes'
require_relative 'offense'

module Umarell
  # One line of a file as it is
  Line = Data.define(:path, :number, :text) do
    def self.all(path)
      lines = File.read(path, encoding: Encoding::UTF_8).scrub.lines
      lines.each_with_index.map { |text, index| new(path:, number: index + 1, text: text.strip) }
    end

    # The offense of a line whose comment silences a tool
    def escape
      tool, comment = text.match(self.class::COMMENT) { |match| match.named_captures.compact.first }
      Offense.new(tool: 'escapes', file: path, line: number, rule: tool, message: comment.strip) if tool
    end
  end

  # The comment that silences each tool, by the tool's name
  Line::COMMENTS = {
    'rubocop' => /#\s*rubocop\s*:\s*(?:disable|todo).*/,
    'reek' => /#\s*:reek:.*/,
    'simplecov' => /#\s*(?::nocov:|simplecov\s*:\s*disable\b).*/,
    'shellcheck' => /#\s*shellcheck\s+disable=.*/,
    'hadolint' => /#\s*hadolint\s+(?:global\s+)?ignore=.*/,
    'zizmor' => /#\s*zizmor:\s*ignore.*/,
    'erb_lint' => /#\s*erblint:disable[^%]*/,
    'trufflehog' => /trufflehog:(?:ignore).*/,
    'biome' => %r{(?:/[/*]|\*|\A)\s*(?:biome-ignore).*},
    'herb' => /<%#\s*herb:(?:disable|linter ignore).*/,
    'jscpd' => /jscpd:(?:ignore-start)/
  }.freeze
  Line::COMMENT = Regexp.union(Line::COMMENTS.map { |tool, pattern| /(?<#{tool}>#{pattern})/ })

  # The suppressions a change adds: comments that silence a tool, new lines in a tool's ignore file, and
  # Qlty limits raised in .umarell.yml
  class Escapes
    # The files that only list what a tool leaves out, each with its tool
    IGNORE_FILES = {
      '.rubocop_todo.yml' => 'rubocop', 'config/brakeman.ignore' => 'brakeman',
      '.bundler-audit.yml' => 'bundler-audit', 'config/bundler-audit.yml' => 'bundler-audit'
    }.freeze
    # The lines of an ignore file that silence nothing: blank lines, comments, brackets and Brakeman's version
    IDLE = /\A(?:#.*|"brakeman_version":.*|[\[\]{},]*)\z/
    LIMITS = Config::FILE

    def self.analysis(tool, request, paths)
      changes = Changes.new(request.base)
      offenses = new(paths, base: changes.merge_base, limits: request.config.limits).found
      [Result.new(status: tool.advisory? || offenses.empty? ? 0 : 1, offenses:,
                  stdout: report(offenses, changes.base_ref, tool))]
    end

    def self.report(offenses, base_ref, tool)
      lines = offenses.map { |offense| "#{offense}\n" }
      return '' if lines.empty?

      "#{lines.join}Suppressions added since #{base_ref}: #{lines.size}#{', advisory' if tool.advisory?}\n"
    end
    private_class_method :report

    def initialize(paths, base:, limits:)
      @paths = paths
      @base = base
      @limits = limits
      @changes = LineChanges.new(base)
    end

    def found
      @paths.include?(LIMITS) ? added + raised : added
    end

    private

    # The comments and the ignore file lines the change adds, in file order
    def added
      existing = @paths.select { |path| File.file?(path) }
      existing.sort.flat_map { |path| IGNORE_FILES.key?(path) ? listed(path) : commented(path) }
    end

    # The limits that were lower at the base, or are gone
    def raised
      higher = base_limits.reject { |name, limit| @limits.fetch(name, Float::INFINITY) <= limit }
      higher.map do |name, limit|
        Offense.new(tool: 'escapes', file: LIMITS, line: nil, rule: 'qlty',
                    message: "#{name} limit was #{limit}, now #{@limits.fetch(name, 'none')}")
      end
    end

    # One offense for the lines the change adds to an ignore file
    def listed(path)
      first, *others = silencing(path)
      return [] unless first

      [Offense.new(tool: 'escapes', file: path, line: first.number, rule: IGNORE_FILES.fetch(path),
                   message: "lines added to the ignore file: #{others.size + 1}")]
    end

    # The lines the change adds to an ignore file, without the idle ones
    def silencing(path)
      lines = Line.all(path)
      @changes.added(path).map { |number| lines[number - 1] }.reject { |line| line.text.match?(IDLE) }
    end

    # The comments the change adds. Git is asked only about a file that holds one
    def commented(path)
      numbers = nil
      Line.all(path).filter_map(&:escape).select do |offense|
        (numbers ||= @changes.added(path)).include?(offense.line)
      end
    end

    def base_limits
      document = YAML.safe_load(Git.read('show', "#{@base}:./#{LIMITS}"), symbolize_names: true)
      document => { qlty: { limits: Hash => limits } }
      limits.select { |_name, limit| limit.is_a?(Numeric) }
    rescue Git::Error, Psych::Exception, NoMatchingPatternError
      {}
    end
  end
end
