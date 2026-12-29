# frozen_string_literal: true

require 'open3'
require 'optparse'

require_relative 'changes'
require_relative 'named_paths'
require_relative 'options'
require_relative 'request'
require_relative 'suggestion'

module Umarell
  # The class responsible of parsing command line arguments
  class Arguments
    DEFAULT_TARGET = './'
    # Unstaged and untracked files, then staged ones, without vendored gems
    LIST_MODIFIED_FILES = [
      %w[git ls-files -z -mo --exclude-standard -- :(exclude,glob)**/vendor/bundle/**],
      %w[git diff --cached --name-only -z --relative -- :(exclude,glob)**/vendor/bundle/**]
    ].freeze
    BANNER = 'Usage: umarell [options] [target ...]'
    # The options that do not go together, by how an error names them
    EXCLUSIVE = { '-m and --changed' => %i[modified changed], '-q and --verbose' => %i[quiet verbose] }.freeze

    # Where the option descriptions start: wide enough for the longest switch, narrow enough for 80 columns
    SWITCH_WIDTH = 20

    # The help is the banner, the options, then the footer's lines
    def initialize(options = Options::RUN, banner: BANNER, footer: [])
      @parser = OptionParser.new("#{banner}\n\nOptions:", SWITCH_WIDTH)
      options.each { |option| @parser.on(*option) }
      @parser.on('-h', '--help', 'Show this help', method(:show_help))
      footer.each { |line| @parser.separator(line) }
      @chosen = {}
    end

    # Parse command line arguments into the request they describe
    def parse
      parse_options
      check
      request
    rescue Git::Error => error
      abort "umarell: #{error.message}"
    end

    private

    # The options given, by name
    attr_reader :chosen

    def parse_options
      @parser.parse!(into: chosen)
    rescue OptionParser::InvalidOption => error
      abort "umarell: invalid option: #{unknown_switch(error.args.first)}, see 'umarell --help'"
    rescue OptionParser::ParseError => error
      abort "umarell: #{error.message}#{Options.hint(error)}, see 'umarell --help'"
    end

    # The switch as it was typed, and the closest one the parser knows
    def unknown_switch(argument)
      switch = argument.split('=').first
      switch + Suggestion.for(switch, @parser.top.long.keys.map { |name| "--#{name}" })
    end

    def show_help(_value)
      puts @parser
      exit
    end

    def targets
      @targets ||= NamedPaths.new(paths: ARGV)
    end

    def check
      missing = targets.missing
      abort "umarell: no such file or directory: #{missing.join(' ')}" if missing.any?

      clash = EXCLUSIVE.find { |_names, pair| chosen.values_at(*pair).all? }
      abort "umarell: #{clash.first} cannot be used together, see 'umarell --help'" if clash
    end

    def request
      check_base
      Request.for(project, **selection, **chosen.except(:modified, :changed))
    end

    # The folder a whole-project run is about; nil when the run is about a selection of files
    def folder
      targets.folder(DEFAULT_TARGET) unless chosen.key?(:modified) || chosen.key?(:changed)
    end

    def project
      folder || DEFAULT_TARGET
    end

    # Not warn, which says nothing under ruby -W0
    def check_base
      base = chosen[:base]
      return unless base

      changes = Changes.new(base, chdir: project)
      changes.base_ref
      $stderr.print "umarell: nothing changed since #{base}: is it the branch this one started from?\n" if changes.none?
    end

    def selection
      return {} if folder
      return { selection: :modified, **modified_files } if chosen[:modified]
      return { selection: :changed, **Changes.new(chosen[:base]).selection(*ARGV) } if chosen[:changed]

      { selection: :targets, files: targets.files }
    end

    # The modified files that exist and the ones that are gone
    def modified_files
      files, deleted = modified_paths.partition { |path| File.file?(path) }
      { files:, deleted: }
    end

    def modified_paths
      paths = LIST_MODIFIED_FILES.map { |command| capture(command) }.join.split("\0").uniq
      paths.map { |path| path.force_encoding(Encoding::UTF_8) }
    end

    # In bytes: a file name can be invalid text in the current locale
    def capture(command)
      output, status = Open3.capture2(*command, *ARGV, binmode: true)
      abort 'umarell: cannot list modified files' unless status.success?

      output
    end
  end
end
