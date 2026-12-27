# frozen_string_literal: true

require_relative 'text'

module Umarell
  module Reporters
    # Says what is running before it prints what every text run does
    class Live < Text
      # Printed before any tool is done, so a long run is never a silent one
      def start(names)
        super
        show([Banner.running(names), ''])
      end
    end
  end
end
