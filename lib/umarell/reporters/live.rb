# frozen_string_literal: true

require_relative '../banner'

module Umarell
  module Reporters
    # The tools write to the terminal themselves; this adds the skip and summary lines
    class Live
      def report(outcome)
        puts Banner.line(outcome) if outcome.state == :skipped
      end

      def finish(outcomes)
        outcomes.each { |outcome| puts Banner.line(outcome) }
      end
    end
  end
end
