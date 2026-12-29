# frozen_string_literal: true

require 'tmpdir'

require_relative 'command'
require_relative 'git'

module Umarell
  # The files of the current folder as a commit has them, in a temporary repository of their own
  class BaseTree
    WHOLE = ['--all'].freeze

    # Files are arguments of git checkout-index: every file, or a list of paths after --
    def self.open(base, files: WHOLE)
      Dir.mktmpdir('umarell-base') do |tree|
        new(base, tree).extract(files)
        yield tree
      end
    end

    def initialize(base, tree)
      @base = base
      @tree = tree
    end

    # Through an index of its own rather than git archive, which leaves out the export-ignore files. With workers=0
    # git writes many files at once, with a process per core
    def extract(files)
      # Named on the command line, which wins over the GIT_DIR a git hook sets
      Git.read("--git-dir=#{@tree}/.git", "--work-tree=#{@tree}", 'init', '--quiet')
      revision = Git.read('rev-parse', "#{@base}:./").chomp
      [['read-tree', revision], ['-c', 'checkout.workers=0', 'checkout-index', '--force', *files]].each do |command|
        Command.new('git', command, environment:, chdir: @tree).run.checked
      end
    end

    private

    def environment
      { 'GIT_DIR' => Git.read('rev-parse', '--absolute-git-dir').chomp, 'GIT_WORK_TREE' => @tree,
        'GIT_INDEX_FILE' => File.join(@tree, '.git/index') }
    end
  end
end
