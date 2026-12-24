# frozen_string_literal: true

module Umarell
  # One finding of one tool, in the shape every tool's output is reduced to
  Offense = Data.define(:tool, :file, :line, :rule, :message)
end
