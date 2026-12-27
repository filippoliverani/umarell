# frozen_string_literal: true

require_relative 'git'

module Umarell
  # Puts new files in git's index for as long as a tool that reads only tracked changes runs
  module Staging
    module_function

    # Stages the untracked files under the paths, or all of them without paths, and every intent-to-add entry
    def with_new_files_staged(paths, &)
      intended = Git.list('diff', '--diff-filter=A', '--name-only', '-z', '--relative')
      untracked = Git.list('ls-files', '-z', '--others', '--exclude-standard', '--', *paths)
      staged(intended + untracked, &)
    ensure
      update('add', '-N', intended) if intended
    end

    def staged(files)
      update('add', files)
      yield
    ensure
      update('reset', '--quiet', files)
    end

    def update(*command, files)
      Git.read(*command, '--', *files) if files.any?
    end
  end
end
