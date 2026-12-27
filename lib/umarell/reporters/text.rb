# frozen_string_literal: true

require_relative '../banner'
require_relative '../progress'

module Umarell
  module Reporters
    # What every text run does: on a terminal it says which tools it is waiting for, and it ends with the summary
    class Text
      def initialize
        @progress = Progress::Silent.new
      end

      def start(names)
        @progress = Progress.for(names)
        show([])
      end

      def done(name)
        @progress.done(name)
      end

      def finish(outcomes)
        show(Banner.summary(outcomes))
      end

      private

      def show(lines)
        @progress.above { puts lines }
      end
    end
  end
end
