# frozen_string_literal: true

require_relative 'git'

module Umarell
  # What a branch changed since its base, committed or not, in paths relative to one folder
  class Changes
    DEFAULT_BASES = %w[origin/HEAD origin/main main].freeze
    WITHOUT_VENDORED_GEMS = ':(exclude,glob)**/vendor/bundle/**'
    DIFF = %w[diff --name-only -z --relative].freeze

    def initialize(base = nil, chdir: '.')
      @base = base
      @chdir = chdir
    end

    # The ref the branch is compared with: the given one, or the remote's default branch, or main
    def base_ref
      @base_ref ||= bases.find { |ref| commit?(ref) } || no_base
    end

    # The commit the branch forked from
    def merge_base
      base = base_ref
      read('merge-base', base, 'HEAD').chomp
    rescue Git::Error => error
      raise unless base

      raise Git::Error, "#{error.message}; no common history between #{base} and HEAD, " \
                        'fetch more of it (shallow clone?)'
    end

    # The changed files that exist, all of them or those under the targets
    def files(*targets)
      paths(*targets).select { |path| file?(path) }
    end

    # The changed files that are gone
    def deleted(*targets)
      paths(*targets).reject { |path| file?(path) }
    end

    # Both, as the members of a request
    def selection(*targets)
      { files: files(*targets), deleted: deleted(*targets) }
    end

    # True when nothing in the whole repository differs from the base, committed or not. False when git cannot tell, as
    # in a shallow clone
    def none?
      root = read('rev-parse', '--show-toplevel').chomp
      self.class.new(base_ref, chdir: root).selection.values.all?(&:empty?)
    rescue Git::Error
      false
    end

    private

    def bases
      @base ? [@base] : DEFAULT_BASES
    end

    def commit?(ref)
      read('rev-parse', '--verify', '--quiet', "#{ref}^{commit}")
    rescue Git::Error
      false
    end

    def no_base
      read('rev-parse', '--git-dir')
      raise Git::Error, "--base #{@base} is not a commit git knows, fetch it first" if @base

      raise Git::Error, "no base to compare with: git knows none of #{DEFAULT_BASES.join(', ')}"
    end

    def paths(*targets)
      pathspecs = ['--', *targets, WITHOUT_VENDORED_GEMS]
      changed = ["#{base_ref}...HEAD", 'HEAD'].flat_map { |revisions| list(*DIFF, revisions, *pathspecs) }
      (changed + list('ls-files', '-z', '--others', '--exclude-standard', *pathspecs)).uniq.sort
    end

    def file?(path)
      File.file?(File.join(@chdir, path))
    end

    def read(*)
      Git.read(*, chdir: @chdir)
    end

    def list(*)
      Git.list(*, chdir: @chdir)
    end
  end
end
