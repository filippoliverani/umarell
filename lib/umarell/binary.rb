# frozen_string_literal: true

require_relative 'command'

module Umarell
  # A tool needs a binary that is not on the PATH
  class MissingBinary < StandardError; end

  # The program an external tool's row runs: its name and the page that says how to install it
  Binary = Data.define(:name, :install_page) do
    # What to run. Raises when it is not on the PATH
    def program
      return name if Command.installed?(name)

      raise MissingBinary, "#{name} is not installed: #{install_page}"
    end
  end
end
