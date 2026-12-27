# frozen_string_literal: true

require 'open3'

module Umarell
  # The one place that reads from git, in bytes: a file name can be invalid text in the current locale
  module Git
    # Git is missing, there is no repository, or a command failed
    class Error < StandardError; end

    # Untranslated messages, so "not a git repository" can be told apart
    ENVIRONMENT = { 'LC_ALL' => 'C' }.freeze

    module_function

    def read(*arguments, chdir: '.', statuses: [0])
      stdout, stderr, status = Open3.capture3(ENVIRONMENT, 'git', '-C', chdir, *arguments, binmode: true)
      raise Error, failure(arguments, stderr) unless statuses.include?(status.exitstatus)

      stdout.force_encoding(Encoding::UTF_8)
    rescue Errno::ENOENT
      raise Error, 'git is not installed'
    rescue Errno::E2BIG
      raise Error, 'too many files for one git command'
    end

    # The entries of a command that separates them with NUL
    def list(*, **)
      read(*, **).split("\0")
    end

    # The files with a line that matches; git exits 1 when there is none. The --no- options override what the user's
    # git configuration can set
    def grep(*, chdir:)
      list('grep', '-lz', '--no-color', '--no-recurse-submodules', '--no-full-name', *, chdir:, statuses: [0, 1])
    end

    def failure(arguments, stderr)
      return 'not a git repository' if stderr.include?('not a git repository')

      reason = stderr.force_encoding(Encoding::UTF_8).scrub.strip
      ["git #{arguments.join(' ')} failed", reason].reject(&:empty?).join(': ')
    end
  end
end
