# frozen_string_literal: true

require 'digest'
require 'json'

require_relative 'git'
require_relative 'spec_records'
require_relative 'spec_run'

module Umarell
  # Which specs executed a mutant's lines, from a spec run recorded with SimpleCov
  class SpecCoverage
    RESULTSET = 'coverage/.resultset.json'
    UNUSABLE = [JSON::ParserError, NoMatchingPatternError, SystemCallError].freeze

    # What stands in when no recorded run can be used: every spec for every mutant
    AllSpecs = Data.define(:specs) do
      def selected?
        false
      end

      def specs_for(_mutant)
        specs
      end
    end

    class << self
      # The recorded coverage when it describes the tree as it is and ran every one of the specs, else AllSpecs
      def load(specs:)
        coverage = new(specs, runs)
        coverage.complete? ? coverage : AllSpecs.new(specs)
      rescue *UNUSABLE
        AllSpecs.new(specs)
      end

      # Keeps what one spec process ran (its run_id, worker_id, spec_files and fingerprint), to go with the
      # coverage SimpleCov writes when it exits
      def record(reporter:, world:, **run)
        passed = reporter.failed_examples.empty? && !world.non_example_failure && ran_all?(reporter, world)
        SpecRecords.add({ **run, passed: })
      end

      # The state of the commit and of every file git does not ignore
      def fingerprint
        digest = Digest::SHA256.new
        [Git.read('rev-parse', 'HEAD'), Git.read('diff', 'HEAD', '--binary', '--no-color', '--no-ext-diff'),
         *untracked].each { |part| digest << part << "\0" }
        digest.hexdigest
      end

      private

      # The processes of the recorded run; raises when one of them failed or ran on another tree
      def runs
        JSON.parse(File.read(RESULTSET), symbolize_names: true) => Hash => resultset
        now = fingerprint
        SpecRecords.read.map do |record|
          SpecRun.parse(record, resultset) => { passed: true, fingerprint: ^now, coverage: [_, *] } => run
          run
        end
      end

      def ran_all?(reporter, world)
        !world.wants_to_quit && reporter.examples.size == world.all_examples.size
      end

      def untracked
        Git.list('ls-files', '-z', '--others', '--exclude-standard').map do |path|
          stat = File.lstat(path)
          [path, stat.size, stat.mtime.to_r].join("\0")
        end
      end
    end

    def initialize(specs, runs)
      @specs = specs
      @runs = runs
    end

    # True when one run ran every spec
    def complete?
      @runs.map(&:run_id).uniq.one? && (@specs - @runs.flat_map(&:spec_files)).empty?
    end

    def selected?
      true
    end

    # The specs of the processes that ran the mutant's lines, the most hits first
    def specs_for(mutant)
      SpecRun.reaching(@runs, MutatedLines.new(mutant)).flat_map(&:spec_files) & @specs
    end
  end
end
