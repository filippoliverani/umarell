# frozen_string_literal: true

require 'json'

# Writes what a spec run with SimpleCov and umarell/rspec leaves in the current directory
module RecordedRun
  module_function

  def finished_suite(failures: 0, examples_run: 3)
    { reporter: instance_double(RSpec::Core::Reporter, examples: Array.new(examples_run),
                                                       failed_examples: Array.new(failures)),
      world: instance_double(RSpec::Core::World, all_examples: Array.new(3), non_example_failure: nil,
                                                 wants_to_quit: false) }
  end

  # Records one run of several processes: the spec files of each, with the hits per line of the files it loaded.
  # The block happens while the run is going on
  def record_spec_run(processes, suite: finished_suite)
    write_files(processes.keys.flatten.to_h { |path| [path, ''] })
    run = { run_id: 'run', fingerprint: Umarell::SpecCoverage.fingerprint, **suite }
    yield if block_given?
    record_processes(processes, run)
  end

  def record_processes(processes, run)
    entries = processes.map.with_index(1) { |process, worker| record_process(process, worker_id: worker.to_s, **run) }
    write_files('coverage/.resultset.json' => JSON.generate(entries.to_h))
  end

  # Records one process; returns its entry in SimpleCov's result set
  def record_process((spec_files, hits), **run)
    Umarell::SpecCoverage.record(spec_files: Array(spec_files), **run)
    coverage = hits.to_h { |path, lines| [File.expand_path(path), { lines: }] }
    ["rspec#{run.fetch(:worker_id)}", { coverage:, **run.slice(:run_id, :worker_id) }]
  end
end
