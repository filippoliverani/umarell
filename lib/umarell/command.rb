# frozen_string_literal: true

require 'open3'

require_relative 'banner'

module Umarell
  # How one command ended: its exit status and, when captured, what it printed
  Result = Data.define(:status, :stdout, :stderr) do
    def success?
      status.zero?
    end

    def output
      stdout + stderr
    end
  end

  # The class responsible for running commands
  class Command
    NOT_FOUND = 127

    def initialize(name, arguments = [], environment: {})
      @name = name
      @arguments = arguments
      @environment = environment
    end

    # Run the command and return its result
    def run
      puts Banner.line("Running #{name}")
      status = spawn_and_wait
      puts Banner.line("#{name} run complete\n")
      Result.new(status:, stdout: '', stderr: '')
    end

    private

    attr_reader :name, :arguments, :environment

    def spawn_and_wait
      Process.wait(Process.spawn(environment, name, *arguments))
      Process.last_status.exitstatus || 1
    rescue Errno::ENOENT
      puts not_found
      NOT_FOUND
    end

    def not_found
      "umarell: #{name}: command not found"
    end
  end

  # Runs one tool without printing and keeps what it wrote, as UTF-8 whatever the locale
  class SilentCommand < Command
    def run
      *output, status = Open3.capture3(environment, name, *arguments)
      stdout, stderr = output.map { |text| text.force_encoding(Encoding::UTF_8).scrub }
      Result.new(status: status.exitstatus || 1, stdout:, stderr:)
    rescue Errno::ENOENT
      Result.new(status: NOT_FOUND, stdout: '', stderr: "#{not_found}\n")
    end
  end
end
