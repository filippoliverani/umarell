# frozen_string_literal: true

require 'fileutils'
require 'tmpdir'

require_relative 'changes'
require_relative 'command'
require_relative 'git'
require_relative 'parsers'
require_relative 'qlty'

module Umarell
  # The Qlty and reek smells some files have in the working tree and lack at the base commit
  class SmellDelta
    REEK = %w[--format json --failure-exit-code 0 --force-exclusion --].freeze
    # Runs Qlty on the files, and reek on the Ruby ones, inside a folder
    RUNNER = lambda do |paths, chdir:|
      ruby = paths.grep(/\.rb\z/)
      smells = Parsers.qlty_smells(Qlty.run('smells', '--', *paths, chdir:))
      smells += Parsers.reek_smells(Command.new('reek', [*REEK, *ruby], chdir:).run.checked.stdout) if ruby.any?
      smells
    end
    CONFIGURATION = %w[.qlty/qlty.toml .reek.yml].freeze

    def self.analysis(_tool, request, paths)
      changes = Changes.new(request.base)
      offenses = new(paths, base: changes.merge_base).call.map(&:offense)
      [Result.new(status: 0, stdout: report(offenses, changes.base_ref), offenses:)]
    end

    def self.report(offenses, base_ref)
      lines = offenses.map { |offense| "#{offense}\n" }
      return "No new code smells since #{base_ref}\n" if lines.empty?

      "#{lines.join}New code smells since #{base_ref}: #{lines.size}, advisory\n"
    end
    private_class_method :report

    def initialize(paths, base:, runner: RUNNER)
      @paths = paths
      @base = base
      @runner = runner
    end

    # The new smells in file order. A smell the base has once accounts for one in the working tree
    def call
      allowance = Hash.new(0).merge(base_smells.map(&:key).tally)
      @runner.call(@paths, chdir: '.').sort_by(&:place).select { |smell| (allowance[smell.key] -= 1).negative? }
    end

    private

    def base_smells
      existing = Git.list('ls-tree', '-r', '-z', '--name-only', @base, '--', *@paths)
      return [] if existing.empty?

      Dir.mktmpdir('umarell-smells') do |tree|
        build_base(tree)
        @runner.call(existing, chdir: tree)
      end
    end

    # The whole tree at the base, with today's configuration, in a repository because Qlty needs one
    def build_base(tree)
      # Named on the command line, which wins over the GIT_DIR a git hook sets
      Git.read("--git-dir=#{tree}/.git", "--work-tree=#{tree}", 'init', '--quiet')
      extract_base(tree)
      FileUtils.mkdir_p(File.join(tree, '.qlty'))
      CONFIGURATION.each { |path| FileUtils.install(path, File.join(tree, path)) if File.file?(path) }
    end

    # Through an index of its own rather than git archive, which leaves out the export-ignore files
    def extract_base(tree)
      revision = Git.read('rev-parse', "#{@base}:./").chomp
      environment = { 'GIT_DIR' => Git.read('rev-parse', '--absolute-git-dir').chomp, 'GIT_WORK_TREE' => tree,
                      'GIT_INDEX_FILE' => File.join(tree, '.git/index') }
      [['read-tree', revision], %w[checkout-index --all --force]].each do |command|
        Command.new('git', command, environment:, chdir: tree).run.checked
      end
    end
  end
end
