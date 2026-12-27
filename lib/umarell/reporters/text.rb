# frozen_string_literal: true

require_relative '../banner'
require_relative '../clock'
require_relative '../progress'

module Umarell
  module Reporters
    # Prints the output of failing and advisory tools, then the summary. On a terminal it says which tools it is
    # waiting for
    class Text
      # A reporter is made when the run starts, also a run that has nothing to analyze and never calls start
      def initialize
        @started = Clock.now
        @progress = Progress::Silent.new
      end

      def start(names)
        @progress = Progress.for(names)
        show([])
      end

      def done(name)
        @progress.done(name)
      end

      def note(name, text)
        @progress.note(name, text)
      end

      def report(outcome)
        show(outcome.digest)
      end

      def finish(outcomes)
        show(Banner.summary(outcomes, Clock.since(@started)))
      end

      private

      def show(lines)
        @progress.above { puts lines }
      end
    end
  end
end
