# frozen_string_literal: true

require_relative 'command'

module Umarell
  # A tool needs a binary that is not installed
  class MissingBinary < StandardError; end

  # The program an external tool's row runs: its name, the page that says how to install it, and the folder of the
  # project where it is looked for before the PATH, if any
  Binary = Data.define(:name, :install_page, :folder) do
    def initialize(folder: nil, **members)
      super
    end

    # What to run in the project. Raises when it is in neither place
    def program(project)
      local(project) || (name if Command.installed?(name)) ||
        raise(MissingBinary, "#{name} is not installed: #{install_page}")
    end

    private

    # Absolute, because the command can run in another folder
    def local(project)
      return unless folder

      path = File.expand_path(File.join(folder, name), project)
      path if File.file?(path) && File.executable?(path)
    end
  end

  # Where npm installs the binaries of the project's own packages
  Binary::NODE_MODULES = 'node_modules/.bin'
end
