# frozen_string_literal: true

require 'json'

require_relative '../version'

module Umarell
  module Reporters
    # Prints one JSON document with every tool's status and offenses
    class Json
      def initialize
        @tools = []
        @offenses = []
      end

      def start(_names); end

      def done(_name); end

      def note(_name, _text); end

      def report(outcome)
        @tools << outcome.summary
        @offenses.concat(outcome.offenses.map(&:to_h))
      end

      def finish(_outcomes)
        puts JSON.generate(version: VERSION, tools: @tools, offenses: @offenses)
      end
    end
  end
end
