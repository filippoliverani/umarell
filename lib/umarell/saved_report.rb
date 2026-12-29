# frozen_string_literal: true

require 'fileutils'
require 'json'
require 'tempfile'

require_relative 'cache_folder'
require_relative 'parsers'

module Umarell
  # A brakeman report kept for later runs under everything that decides it. A folder that cannot be read or written
  # only means that nothing is kept
  class SavedReport
    DAY = 24 * 60 * 60
    # Makes the folder, or deletes the reports in it no run can ask for again: the day is part of what decides one
    PREPARE = lambda do |folder|
      FileUtils.mkdir_p(folder)
      FileUtils.rm_f(Dir.glob(File.join(folder, '*')).select { |path| Time.now - File.mtime(path) > DAY })
    end
    # Through a temporary file, which only this user can read, so that a run at the same time never sees half a report
    REPLACE = lambda do |path, text|
      Tempfile.create('report', File.dirname(path)) do |file|
        file.write(text)
        file.close
        File.rename(file.path, path)
      end
    end

    def initialize(inputs)
      @inputs = inputs
    end

    # Nil when there is none, or a damaged one
    def read
      Parsers.brakeman_report(File.read(path, encoding: Encoding::UTF_8))
    rescue SystemCallError, ArgumentError, JSON::ParserError
      nil
    end

    # The report in the text, saved when it is complete and the block says a later run can have it
    def keep(text)
      Parsers.brakeman_report(text).tap { |report| write(text) if report.complete? && yield }
    end

    private

    def write(text)
      place = path
      PREPARE.call(File.dirname(place))
      REPLACE.call(place, text)
    rescue SystemCallError, ArgumentError
      nil
    end

    def path
      CacheFolder.path('brakeman', @inputs)
    end
  end
end
