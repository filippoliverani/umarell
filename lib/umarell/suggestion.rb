# frozen_string_literal: true

require 'did_you_mean'

module Umarell
  # What an error message adds after a mistyped name: the closest of the known ones, when one is close
  module Suggestion
    module_function

    def for(typo, names)
      closest = DidYouMean::SpellChecker.new(dictionary: names).correct(typo).first
      closest ? " (did you mean #{closest}?)" : ''
    end
  end
end
