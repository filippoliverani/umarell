# frozen_string_literal: true

# Required from a project's test helper, after SimpleCov.start and minitest: records what each test process ran,
# so that `umarell mutations` runs only the tests that reach a mutant. Without SimpleCov running it does nothing
require_relative 'spec_coverage'

module Umarell
  # Tells umarell what a minitest process ran, when the run ends
  class MinitestRecorder < Minitest::AbstractReporter
    # True when Rails' parallelize hands the tests to workers, whose coverage SimpleCov does not keep under this process
    WORKERS = lambda do
      defined?(ActiveSupport::Testing::ParallelizeExecutor) &&
        Minitest.parallel_executor.is_a?(ActiveSupport::Testing::ParallelizeExecutor)
    end
    FILES = lambda do |runnable|
      runnable.runnable_methods.filter_map { |name| runnable.instance_method(name).source_location&.first }
    end

    def initialize(fingerprint)
      super()
      @passed = true
      @ran = 0
      @fingerprint = fingerprint
      @root = "#{Dir.pwd}/"
    end

    # A skipped test does not fail the run
    def record(result)
      @ran += 1
      @passed &&= result.failures.grep_v(Minitest::Skip).empty?
    end

    def report
      SpecRecords.add({ run_id: SimpleCov.run_id, worker_id: SimpleCov.worker_id, spec_files:,
                        fingerprint: @fingerprint, passed: @passed && ran_all? && !WORKERS.call })
    end

    private

    # The options do not say it: Rails keeps the line in `bin/rails test a_test.rb:5` out of them
    def ran_all?
      @ran == Minitest::Runnable.runnables.sum { |runnable| runnable.runnable_methods.size }
    end

    def spec_files
      files = Minitest::Runnable.runnables.flat_map(&FILES).map { |file| File.expand_path(file, @root) }.uniq
      files.select { |file| file.start_with?(@root) }.map { |file| file.delete_prefix(@root) }
    end
  end
end

if defined?(SimpleCov) && Coverage.running?
  fingerprint = begin
    Umarell::SpecCoverage.fingerprint
  rescue Umarell::Git::Error
    nil
  end
  Minitest.extensions << 'umarell'
  Minitest.define_singleton_method(:plugin_umarell_init) do |_options|
    reporter << Umarell::MinitestRecorder.new(fingerprint)
  end
end
