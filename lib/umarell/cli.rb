# frozen_string_literal: true

require_relative 'arguments'
require_relative 'binary'
require_relative 'biome_defaults'
require_relative 'brakeman_defaults'
require_relative 'brakeman_scan'
require_relative 'bundler_audit_config'
require_relative 'cassettes'
require_relative 'command'
require_relative 'coverage'
require_relative 'erb_lint_cache'
require_relative 'escapes'
require_relative 'herb_config'
require_relative 'jscpd_defaults'
require_relative 'missing_specs'
require_relative 'mutations'
require_relative 'new_clones'
require_relative 'npm_advisories'
require_relative 'npm_lockfile'
require_relative 'outcome'
require_relative 'parsers'
require_relative 'quality_limits'
require_relative 'reek_defaults'
require_relative 'reporters/compact'
require_relative 'reporters/github'
require_relative 'reporters/json'
require_relative 'reporters/live'
require_relative 'reporters/text'
require_relative 'reporters/verbose'
require_relative 'rubocop_defaults'
require_relative 'secrets'
require_relative 'smell_delta'
require_relative 'subcommand_arguments'
require_relative 'targets'
require_relative 'tool'

module Umarell
  # External tools run inside the project folder, on paths relative to it
  IN_PROJECT = ->(request) { { chdir: request.project } }

  # Both Qlty rows need the one binary
  QLTY = Binary.new(name: 'qlty', install_page: 'https://github.com/qltysh/qlty#installation')

  TOOLS = [
    Tool.new(name: 'bundler-audit', options: %w[check --update], config_options: BundlerAuditConfig.method(:options),
             targets: Targets.method(:locked_project), json_options: %w[--quiet --format json],
             parser: Parsers.method(:bundler_audit)),
    # -o wins over :output_files: in config/brakeman.yml, which leaves nothing on stdout to read
    Tool.new(name: 'brakeman', options: %w[-q --no-pager --no-summary -o /dev/stdout],
             config_options: BrakemanDefaults.method(:options), targets: Targets.method(:rails_app),
             json_options: %w[-f json], analysis: BrakemanScan.method(:analysis), parser: Parsers.method(:brakeman)),
    Tool.new(name: 'rubocop', options: %w[--force-exclusion --only-recognized-file-types],
             command_options: RubocopDefaults.method(:command_options), autofix_options: ['-a'],
             json_options: %w[--format json --no-display-cop-names], parser: Parsers.method(:rubocop)),
    Tool.new(name: 'erb_lint', options: ['--allow-no-files'], config_options: ErbLintCache.method(:options),
             autofix_options: ['-a'], targets: Targets.method(:templates), json_options: %w[--format json],
             parser: Parsers.method(:erb_lint)),
    Tool.new(name: 'reek', options: ['--force-exclusion'], config_options: ReekDefaults.method(:options),
             json_options: %w[--format json], parser: Parsers.method(:reek)),
    Tool.new(name: 'trufflehog',
             binary: Binary.new(name: 'trufflehog',
                                install_page: 'https://github.com/trufflesecurity/trufflehog#floppy_disk-installation'),
             options: %w[filesystem --fail --fail-on-scan-errors --results=verified,unknown --no-update --json],
             command_options: IN_PROJECT, targets: Targets.method(:secrets), analysis: Secrets.method(:analysis),
             parser: Parsers.method(:trufflehog)),
    Tool.new(name: 'shellcheck',
             binary: Binary.new(name: 'shellcheck', install_page: 'https://github.com/koalaman/shellcheck#installing'),
             command_options: IN_PROJECT, targets: Targets.method(:shell_scripts), json_options: %w[--format json],
             parser: Parsers.method(:shellcheck)),
    Tool.new(name: 'hadolint',
             binary: Binary.new(name: 'hadolint', install_page: 'https://github.com/hadolint/hadolint#install'),
             command_options: IN_PROJECT, targets: Targets.method(:dockerfiles), json_options: %w[--format json],
             parser: Parsers.method(:hadolint)),
    # GitHub's $/ form, which zizmor asks for, is an error to actionlint 1.7.12: drop both patterns when a release
    # accepts it
    Tool.new(name: 'actionlint',
             binary: Binary.new(name: 'actionlint',
                                install_page: 'https://github.com/rhysd/actionlint/blob/main/docs/install.md'),
             options: ['-ignore', 'reusable workflow call "\$/', '-ignore', 'specifying action "\$/'],
             command_options: IN_PROJECT, targets: Targets.method(:workflows),
             json_options: ['-format', '{{json .}}'], parser: Parsers.method(:actionlint)),
    Tool.new(name: 'zizmor',
             binary: Binary.new(name: 'zizmor', install_page: 'https://docs.zizmor.sh/installation/'),
             options: ['--offline'], command_options: IN_PROJECT, targets: Targets.method(:github_automation),
             json_options: %w[--format json], parser: Parsers.method(:zizmor)),
    Tool.new(name: 'biome',
             binary: Binary.new(name: 'biome',
                                install_page: 'https://biomejs.dev/installation/install-biome/',
                                folder: Binary::NODE_MODULES),
             options: %w[lint --diagnostic-level=error --max-diagnostics=none --no-errors-on-unmatched],
             config_options: BiomeDefaults.method(:options), command_options: IN_PROJECT,
             autofix_options: ['--write'], targets: Targets.method(:web_sources),
             json_options: ['--reporter=rdjson'], parser: Parsers.method(:biome)),
    Tool.new(name: 'herb-lint',
             binary: Binary.new(name: 'herb-lint',
                                install_page: 'https://herb-tools.dev/projects/linter',
                                folder: Binary::NODE_MODULES),
             command_options: IN_PROJECT, autofix_options: ['--fix'], targets: Targets.method(:herb_templates),
             json_options: ['--json'], analysis: HerbConfig.method(:analysis), parser: Parsers.method(:herb_lint)),
    # No config_options: in the project's .npmrc include=dev wins over --omit=dev, and audit-level sets what fails
    Tool.new(name: 'npm-audit',
             binary: Binary.new(name: 'npm',
                                install_page: 'https://docs.npmjs.com/downloading-and-installing-node-js-and-npm/'),
             options: %w[audit --omit=dev], command_options: IN_PROJECT, targets: Targets.method(:npm_locked_project),
             json_options: ['--json'], analysis: NpmAdvisories.method(:analysis), parser: Parsers.method(:npm_audit)),
    Tool.new(name: 'smells', binary: QLTY, advisory: true, targets: Targets.method(:smell_sources),
             analysis: SmellDelta.method(:analysis)),
    Tool.new(name: 'qlty', binary: QLTY, targets: Targets.method(:limited_project),
             analysis: QualityLimits.method(:analysis)),
    # --exit-code=0 --threshold 100 win over a .jscpd.json that would exit 1 on any clone
    Tool.new(name: 'jscpd', advisory: true,
             binary: Binary.new(name: 'jscpd',
                                install_page: 'https://jscpd.dev/start/installation',
                                folder: Binary::NODE_MODULES),
             options: %w[--reporters json --new-only --exit-code=0 --threshold 100],
             config_options: JscpdDefaults.method(:options), command_options: IN_PROJECT,
             targets: Targets.method(:clone_sources),
             analysis: NewClones.method(:analysis), parser: Parsers.method(:jscpd)),
    Tool.new(name: 'cassettes', advisory: true, targets: Targets.method(:cassettes),
             analysis: Cassettes.method(:analysis)),
    Tool.new(name: 'escapes', advisory: true, targets: Targets.method(:suppressions),
             analysis: Escapes.method(:analysis)),
    Tool.new(name: 'npm-lockfile', targets: Targets.method(:npm_locked_project),
             analysis: NpmLockfile.method(:analysis)),
    Tool.new(name: 'specs', advisory: true, targets: Targets.method(:spec_sources),
             analysis: MissingSpecs.method(:analysis))
  ].freeze

  # What each subcommand runs: checks on the specs, never part of a plain run
  SUBCOMMANDS = {
    'coverage' => [Tool.new(name: 'coverage', summary: 'Fail when no spec ran a changed line',
                            targets: Targets.method(:coverage), analysis: Coverage.method(:analysis),
                            parser: Parsers.method(:undercover))],
    'mutations' => [Tool.new(name: 'mutations', summary: 'List the changes no spec notices', advisory: true,
                             targets: Targets.method(:mutants), analysis: Mutations.method(:analysis))]
  }.freeze

  # What the help of a plain run says below its options: the names --only and --except take, and the subcommands
  HELP_FOOTER = [
    '', 'Tools:', *TOOLS.map(&:name).each_slice(6).map { |names| "    #{names.join(', ')}" },
    '', 'Commands, each with its own --help:',
    *SUBCOMMANDS.map { |name, tools| "    umarell #{name.ljust(13)}#{tools.first.summary}" }
  ].freeze

  # The class responsible of handling command line logic
  class CLI
    # The exit status of a run stopped with ctrl-c, as a shell reports it
    INTERRUPTED = 130
    NOTHING = { modified: 'no modified files', changed: 'no changed files', targets: 'no files in the targets' }.freeze
    # What prints the run, by Request#reporting
    REPORTERS = {
      compact: Reporters::Compact, github: Reporters::Github, json: Reporters::Json,
      quiet: Reporters::Text, verbose: Reporters::Verbose, text: Reporters::Live
    }.freeze

    # Runs the subcommand the first argument names, or every tool; returns the process exit status
    def self.start(argv = ARGV)
      name = argv.first
      return new.run unless SUBCOMMANDS.key?(name)

      argv.shift
      tools = SUBCOMMANDS.fetch(name)
      new(tools, SubcommandArguments.new(name, tools.first.summary)).run
    end

    def initialize(tools = TOOLS, arguments = Arguments.new(footer: HELP_FOOTER))
      @tools = tools
      @arguments = arguments
    end

    # Entry point to start the application; returns the process exit status
    def run
      finish(analyze)
    rescue Interrupt
      # Not warn, which says nothing under ruby -W0. The line break ends the line the terminal echoed ^C on
      $stderr.print "\numarell: interrupted\n"
      INTERRUPTED
    end

    private

    def finish(outcomes)
      reporter.finish(outcomes)
      outcomes.map(&:state).include?(:failed) ? 1 : 0
    end

    # One outcome per tool; none when a selection of files was asked for and holds none
    def analyze
      tools = selected_tools
      request.nothing_selected? ? nothing_to_analyze : run_tools(tools)
    end

    # The tools start together and are reported in table order
    def run_tools(tools)
      reporter.start(tools.map(&:name))
      tools.map { |tool| start(tool) }.map { |wait| report(wait.call) }
    end

    def nothing_to_analyze
      puts "umarell: #{NOTHING.fetch(request.selection)}" unless request.json?
      []
    end

    # Starts the tool and returns what waits for its outcome. With autofix the wait itself runs it, so the tools
    # run one after another: rubocop, erb_lint, biome and herb-lint rewrite files
    def start(tool)
      run = -> { done(outcome_of(tool)) }
      return run if request.autofix?

      # The wait raises what the tool raised, so the thread does not print it too
      Thread.new(&run).tap { |thread| thread.report_on_exception = false }.method(:value)
    end

    # Runs the tool, and hands the reporter what it says about its progress
    def outcome_of(tool)
      tool.run(request) { |text| reporter.note(tool.name, text) }
    end

    # Tells the reporter as soon as the tool ends, before the tools above it in the table have been reported
    def done(outcome)
      reporter.done(outcome.name)
      outcome
    end

    def report(outcome)
      reporter.report(outcome)
      outcome
    end

    def selected_tools
      error = request.filter_error(@tools.map(&:name))
      abort "umarell: #{error}, see 'umarell --help'" if error

      @tools.select { |tool| request.selects?(tool.name) }.map { |tool| tool.configured(request.config) }
    end

    def request
      @request ||= @arguments.parse
    end

    def reporter
      @reporter ||= REPORTERS.fetch(request.reporting).new
    end
  end
end
