# frozen_string_literal: true

require_relative 'live'

module Umarell
  module Reporters
    # Prints each offense on one line, between the lines of a text run
    class Compact < Live
      def report(outcome)
        show(outcome.listed)
      end
    end
  end
end
