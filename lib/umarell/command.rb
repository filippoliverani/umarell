# frozen_string_literal: true

require 'open3'

module Umarell
  # How one command or analysis ended: its exit status, what it printed and the offenses read from it
  Result = Data.define(:status, :stdout, :stderr, :offenses) do
    def initialize(stdout: '', stderr: '', offenses: [], **members)
      super
    end

    # What a tool that could not run leaves
    def self.failure(reason)
      new(status: 1, stderr: "umarell: #{reason}\n")
    end

    # Itself, for the caller that can only go on with a success
    def checked
      success? ? self : raise(CommandFailed, self)
    end

    def success?
      status.zero?
    end

    def output
      stdout + stderr
    end
  end

  # A command an analysis depends on failed; the tool ends with that command's result
  class CommandFailed < StandardError
    attr_reader :result

    def initialize(result)
      @result = result
      super(result.output)
    end
  end

  # Runs one command without a shell and keeps what it wrote, as UTF-8 whatever the locale
  class Command
    NOT_FOUND = 127

    # True when an executable of that name is on the PATH
    def self.installed?(name)
      ENV.fetch('PATH', '').split(File::PATH_SEPARATOR).any? do |folder|
        path = File.join(folder, name)
        File.file?(path) && File.executable?(path)
      end
    end

    def initialize(name, arguments = [], environment: {}, **spawn_options)
      @name = name
      @arguments = arguments
      @environment = environment
      @spawn_options = spawn_options
    end

    def run
      capture
    rescue Errno::ENOENT
      Result.new(status: NOT_FOUND, stderr: "umarell: #{@name}: command not found\n")
    rescue Errno::E2BIG
      Result.failure("#{@name}: too many files for one command, select fewer")
    end

    private

    def capture
      *output, status = Open3.capture3(@environment, @name, *@arguments, **@spawn_options)
      stdout, stderr = output.map { |text| text.force_encoding(Encoding::UTF_8).scrub }
      Result.new(status: status.exitstatus || 1, stdout:, stderr:)
    end
  end
end
