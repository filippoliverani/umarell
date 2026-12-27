# frozen_string_literal: true

require_relative 'text'

module Umarell
  module Reporters
    # Says what is running, prints what each tool printed under the tool's line, then the summary
    class Live < Text
      # Printed before any tool is done, so a long run is never a silent one
      def start(names)
        super
        show([Banner.running(names), ''])
      end

      def report(outcome)
        show(outcome.transcript)
      end
    end
  end
end
