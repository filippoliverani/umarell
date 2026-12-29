# frozen_string_literal: true

module Umarell
  # One finding of one tool, in the shape every tool's output is reduced to
  Offense = Data.define(:tool, :file, :line, :rule, :message) do
    # On one line, without the file or the line when the tool gives none
    def to_s
      place = "#{[file, line].compact.join(':')}: " if file
      "#{place}(#{rule}) #{message.split(/\s*\R\s*/).join(' ')}"
    end
  end

  # A code smell: its offense, the key that recognises it in another version of the tree, and Qlty's effort to fix it
  Smell = Data.define(:offense, :key, :minutes) do
    # A message counts lines or methods: those numbers are not part of what the smell is
    def self.of(offense, minutes: 0)
      new(offense:, minutes:, key: [offense.rule, offense.file, offense.message.gsub(/\b\d+\b/, '#')])
    end

    # The smell of code repeated in other places: known by the files it spans, and saying where else it is
    def repeated(places)
      files = [offense.file, *places.map(&:first)]
      elsewhere = places.map { |place| place.join(':') }
      with(offense: offense.with(message: "#{offense.message}: #{elsewhere.join(', ')}"),
           key: [offense.rule, files.sort])
    end

    # Its key ends with the files it spans, where the others end with a message
    def repeated?
      key.last.is_a?(Array)
    end

    # Where it is listed: by file, then line
    def place
      offense.to_h.values_at(:file, :line, :rule, :message)
    end
  end
end
