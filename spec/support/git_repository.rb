# frozen_string_literal: true

require 'fileutils'

# Builds a real git repository in the current directory
module GitRepository
  IDENTITY = %w[-c user.name=Umarell -c user.email=umarell@example.com -c commit.gpgsign=false].freeze
  # Kept from before a spec stubs it
  NEW_COMMAND = Umarell::Command.method(:new)

  module_function

  def init_repository
    git('init', '--quiet', '--initial-branch=main')
  end

  def write_files(files)
    files.each do |path, content|
      FileUtils.mkdir_p(File.dirname(path))
      File.write(path, content)
    end
  end

  # Commits everything in the current directory and returns the commit
  def commit_all(message = 'A commit')
    git('add', '.')
    git('commit', '--quiet', '--allow-empty', '--message', message)
    `git rev-parse HEAD`.chomp
  end

  def git_status
    `git status --short`.lines.map(&:chomp).sort
  end

  # Umarell's own git commands for a spec that stubs them
  def real_git
    ->(arguments, options) { NEW_COMMAND.call('git', arguments, **options).run }
  end

  def git(*)
    system('git', *IDENTITY, *, exception: true)
  end
end
