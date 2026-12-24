# frozen_string_literal: true

require_relative 'live'

module Umarell
  module Reporters
    # Prints the output of failing tools only, then the summary
    class Quiet < Live
      def report(outcome)
        output = outcome.output
        puts Banner.line(outcome), output unless output.empty?
      end
    end
  end
end
