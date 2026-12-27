# frozen_string_literal: true

require_relative 'live'

module Umarell
  module Reporters
    # Prints each offense as a GitHub Actions annotation, between the lines of a text run
    class Github < Live
      def report(outcome)
        show(outcome.annotated)
      end
    end
  end
end
