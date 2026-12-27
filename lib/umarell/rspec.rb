# frozen_string_literal: true

# Required from a project's spec helper, after SimpleCov.start: records what each spec process ran, so that
# `umarell mutations` runs only the specs that reach a mutant. Without SimpleCov running it does nothing
require_relative 'spec_coverage'

if defined?(SimpleCov) && Coverage.running?
  fingerprint = begin
    Umarell::SpecCoverage.fingerprint
  rescue Umarell::Git::Error
    nil
  end
  RSpec.configure do |config|
    config.after(:suite) do
      spec_files = config.files_to_run.map { |file| File.expand_path(file).delete_prefix("#{Dir.pwd}/") }
      Umarell::SpecCoverage.record(
        run_id: SimpleCov.run_id, worker_id: SimpleCov.worker_id, spec_files:, fingerprint:,
        reporter: config.reporter, world: RSpec.world
      )
    end
  end
end
