# frozen_string_literal: true

module Umarell
  # One offense as the workflow command GitHub Actions turns into an annotation on the diff
  Annotation = Data.define(:level, :offense) do
    def to_s
      "::#{level} #{properties}::#{offense.message.gsub(/[%\r\n]/, self.class::MESSAGE)}"
    end

    private

    # What the offense lacks is left out: bundler-audit names no line, qlty no file
    def properties
      { file: offense.file.to_s.delete_prefix('./'), line: offense.line.to_s, title: offense.rule.to_s }
        .reject { |_key, value| value.empty? }
        .map { |key, value| "#{key}=#{value.gsub(/[%\r\n:,]/, self.class::PROPERTY)}" }.join(',')
    end
  end

  # What GitHub reads as syntax, and how it wants it written
  Annotation::MESSAGE = { '%' => '%25', "\r" => '%0D', "\n" => '%0A' }.freeze
  Annotation::PROPERTY = Annotation::MESSAGE.merge(':' => '%3A', ',' => '%2C').freeze
end
