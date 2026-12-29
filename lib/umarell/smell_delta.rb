# frozen_string_literal: true

require 'fileutils'

require_relative 'base_tree'
require_relative 'changes'
require_relative 'command'
require_relative 'git'
require_relative 'parsers'
require_relative 'qlty'
require_relative 'reek_defaults'

module Umarell
  # The Qlty and reek smells some files have in the working tree and lack at the base commit
  class SmellDelta
    REEK = %w[--format json --failure-exit-code 0 --force-exclusion].freeze
    # The value raises what the block raised, so the thread does not print it too
    CONCURRENTLY = ->(&block) { Thread.new(&block).tap { |thread| thread.report_on_exception = false } }
    REEK_SMELLS = lambda do |config, ruby, chdir:|
      Parsers.reek_smells(Command.new('reek', [*REEK, *config, '--', *ruby], chdir:).run.checked.stdout)
    end
    RUN = lambda do |reek_config, paths, chdir:|
      ruby = paths.grep(/\.rb\z/)
      reek = CONCURRENTLY.call { ruby.any? ? REEK_SMELLS.call(reek_config, ruby, chdir:) : [] }
      Parsers.qlty_smells(Qlty.run('smells', '--', *paths, chdir:)) + reek.value
    end
    # Copies today's configuration into a tree, so that a change to it does not make every smell new
    CONFIGURE = lambda do |tree|
      FileUtils.mkdir_p(File.join(tree, '.qlty'))
      %w[.qlty/qlty.toml .reek.yml].each { |path| FileUtils.install(path, File.join(tree, path)) if File.file?(path) }
    end

    def self.analysis(_tool, request, paths)
      changes = Changes.new(request.base)
      delta = new(paths, base: changes.merge_base, runner: runner(ReekDefaults.options(request)))
      offenses = delta.call.map(&:offense)
      [Result.new(status: 0, stdout: report(offenses, changes.base_ref), offenses:)]
    end

    def self.runner(reek_config)
      ->(paths, chdir:) { RUN.call(reek_config, paths, chdir:) }
    end

    def self.report(offenses, base_ref)
      lines = offenses.map { |offense| "#{offense}\n" }
      return "No new code smells since #{base_ref}\n" if lines.empty?

      "#{lines.join}New code smells since #{base_ref}: #{lines.size}, advisory\n"
    end
    private_class_method :report

    def initialize(paths, base:, runner:)
      @paths = paths
      @base = base
      @runner = runner
    end

    # The new smells in file order. A smell the base has once accounts for one in the working tree
    def call
      current = CONCURRENTLY.call { @runner.call(@paths, chdir: '.') }
      allowance = Hash.new(0).merge(base_smells(current).map(&:key).tally)
      current.value.sort_by(&:place).select { |smell| (allowance[smell.key] -= 1).negative? }
    end

    private

    def base_smells(current)
      existing = Git.list('ls-tree', '-r', '-z', '--name-only', @base, '--', *@paths)
      return [] if existing.empty?

      partial_base_smells(existing, current) || smells_at_base(existing)
    end

    # From the compared files alone, nil when they are not enough: Qlty looks for repeated code in the whole tree, and
    # a symbolic link can lead to any file of it
    def partial_base_smells(existing, current)
      return if links_at_base?

      smells = smells_at_base(existing, files: ['--', *existing])
      smells if current.value.none?(&:repeated?)
    end

    def links_at_base?
      Git.list('ls-tree', '-r', '-z', @base, '--', *@paths).any? { |entry| entry.start_with?('120000 ') }
    end

    def smells_at_base(paths, **)
      BaseTree.open(@base, **) do |tree|
        CONFIGURE.call(tree)
        @runner.call(paths, chdir: tree)
      end
    end
  end
end
