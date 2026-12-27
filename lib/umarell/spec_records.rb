# frozen_string_literal: true

require 'fileutils'
require 'json'

module Umarell
  # The files a recorded spec run leaves, one per spec process
  module SpecRecords
    FILES = 'coverage/spec_runs/*.json'

    module_function

    def read
      Dir.glob(FILES).map { |path| JSON.parse(File.read(path), symbolize_names: true) }
    end

    # Adds the record of one process and drops those of earlier runs: SimpleCov numbers a single process by its
    # pid, so each run would leave one more
    def add(record)
      FileUtils.rm_f(Dir.glob(FILES).reject { |path| recorded_by?(record.fetch(:run_id), path) })
      write(FILES.sub('*', record.fetch(:worker_id)), JSON.generate(record))
    end

    # A parallel process of the same run may delete the file first
    def recorded_by?(run_id, path)
      File.read(path).include?(run_id.to_json)
    rescue SystemCallError
      false
    end

    # In one move, so that no parallel process reads half a record
    def write(path, content)
      FileUtils.mkdir_p(File.dirname(path))
      File.write("#{path}.new", content)
      File.rename("#{path}.new", path)
    end
  end
end
