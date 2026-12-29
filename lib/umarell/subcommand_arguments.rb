# frozen_string_literal: true

require_relative 'arguments'
require_relative 'targets'

module Umarell
  # The command line of a subcommand: fewer options, and paths that narrow what changed since the base
  class SubcommandArguments < Arguments
    def initialize(name, summary)
      super(Options::SUBCOMMAND, banner: "Usage: umarell #{name} [options] [path ...]\n\n#{summary}")
    end

    private

    # A folder among the paths is its files, never another project
    def folder
      DEFAULT_TARGET if targets.paths.empty?
    end

    # Every subcommand compares with the base, so a run without one stops here
    def check_base
      Changes.new(chosen[:base]).merge_base
      super
    end

    def selection
      folder ? {} : { selection: :targets, files: Targets.relative(targets.files) }
    end
  end
end
