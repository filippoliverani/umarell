# frozen_string_literal: true

require 'open3'
require 'optparse'

require_relative 'request'
require_relative 'version'

module Umarell
  # The class responsible of parsing command line arguments
  class Arguments
    DEFAULT_TARGET = './'
    # Unstaged and untracked files, then staged ones, without vendored gems
    LIST_MODIFIED_FILES = [
      %w[git ls-files -z -mo --exclude-standard -- :(exclude,glob)**/vendor/bundle/**],
      %w[git diff --cached --name-only -z --relative -- :(exclude,glob)**/vendor/bundle/**]
    ].freeze
    BANNER = 'Usage: umarell [options] [target]'
    FORMATS = %i[text json].freeze
    OPTIONS = [
      ['-a', '--autofix', 'Autofix violations (if supported)'],
      ['-m', '--modified', 'Run on modified files'],
      ['-q', '--quiet', 'Print only failing tools and the summary'],
      ['-f', '--format FORMAT', FORMATS, 'Output format: text (default) or json']
    ].freeze

    def initialize
      @options = {}
    end

    # Parse command line arguments into the request they describe
    def parse
      parse_options
      request(ARGV.pop || DEFAULT_TARGET)
    end

    private

    def parse_options
      parser.parse!(into: @options)
    rescue OptionParser::ParseError => error
      abort "umarell: #{error.message}, see 'umarell --help'"
    end

    def parser
      options = OPTIONS + [['-v', '--version', 'Show version', method(:show_version)]]
      options.each_with_object(OptionParser.new(BANNER)) { |option, parser| parser.on(*option) }
    end

    def show_version(_value)
      puts "umarell: #{VERSION}"
      exit
    end

    def request(target)
      return Request.for(DEFAULT_TARGET, files: modified_files(target), **@options) if @options[:modified]
      return Request.for(DEFAULT_TARGET, files: [target], **@options) if File.file?(target)

      Request.for(target, **@options)
    end

    def modified_files(target)
      paths = list_modified(target).split("\0").uniq.map { |path| path.force_encoding(Encoding::UTF_8) }
      paths.select { |path| File.file?(path) }
    end

    def list_modified(target)
      LIST_MODIFIED_FILES.map { |command| capture(command, target) }.join
    end

    # In bytes: a file name can be invalid text in the current locale
    def capture(command, target)
      output, status = Open3.capture2(*command, target, binmode: true)
      abort 'umarell: cannot list modified files' unless status.success?

      output
    end
  end
end
