# frozen_string_literal: true

require_relative 'text'

module Umarell
  module Reporters
    # Prints the output of failing and advisory tools only, then the summary
    class Quiet < Text
      def report(outcome)
        show(outcome.digest)
      end
    end
  end
end
