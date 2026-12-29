# frozen_string_literal: true

require 'date'

require_relative 'brakeman_defaults'
require_relative 'git'

module Umarell
  # What decides brakeman's report on a base, besides the versions and the options
  module BrakemanInputs
    LOCKFILE = 'Gemfile.lock'

    module_function

    # The files of the base, those outside it that brakeman reads, and the day, because brakeman warns as a Rails or
    # Ruby version nears its end of life
    def of(base)
      outside = [*BrakemanDefaults.shared_files, *ignored_lockfile]
      [Git.read('rev-parse', "#{base}:./"), Date.today.to_s, ENV.fetch('BUNDLE_GEMFILE', ''),
       *outside.flat_map { |path| [path, File.binread(path)] }]
    end

    # False when brakeman reads one more file: the ignore file a configuration names, which it looks for in the
    # current folder and not in the tree
    def complete?(tree)
      !BrakemanDefaults.settings(tree).key?(:ignore_file)
    end

    # The lockfile when git ignores it, in a list
    def ignored_lockfile
      Git.list('ls-files', '-z', '--others', '--ignored', '--exclude-standard', '--', LOCKFILE)
    end
  end
end
