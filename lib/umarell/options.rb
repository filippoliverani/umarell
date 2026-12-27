# frozen_string_literal: true

require_relative 'version'

module Umarell
  # The options of the command line, each as OptionParser takes it
  module Options
    SHOW_VERSION = lambda do |_value|
      puts "umarell: #{VERSION}"
      exit
    end

    # Of a plain run
    RUN = [
      ['-a', '--autofix', 'Autofix violations (if supported)'],
      ['-m', '--modified', 'Run on modified files'],
      ['-c', '--changed', 'Run on the files changed since the base'],
      ['--base REF', 'Compare with REF instead of the default branch'],
      ['--only TOOLS', Array, 'Run only these tools (comma separated)'],
      ['--except TOOLS', Array, 'Run all but these tools (comma separated)'],
      ['--strict', 'Fail when an external tool is not installed'],
      ['-q', '--quiet', 'Print only failing tools and the summary'],
      ['--verbose', 'Print the output of passing tools too'],
      ['-f', '--format FORMAT', %i[text json github], 'Output format: text (default), json or github'],
      ['-v', '--version', 'Show version', SHOW_VERSION]
    ].freeze

    SUBCOMMAND = RUN.select { |option| option.grep(/\A--(base|quiet|verbose|format)\b/).any? }.freeze
  end
end
