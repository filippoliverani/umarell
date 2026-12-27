# frozen_string_literal: true

require_relative 'live'

module Umarell
  module Reporters
    # Prints what every tool printed, passing ones included
    class Verbose < Live
      def report(outcome)
        show(outcome.transcript)
      end
    end
  end
end
