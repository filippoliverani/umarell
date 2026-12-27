# frozen_string_literal: true

require_relative '../banner'

module Umarell
  module Reporters
    # What every text run ends with: the summary
    class Text
      def start(_names); end

      def finish(outcomes)
        puts Banner.summary(outcomes)
      end
    end
  end
end
