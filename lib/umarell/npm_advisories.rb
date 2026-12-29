# frozen_string_literal: true

require_relative 'offense'

module Umarell
  # The advisories in the document of npm audit
  module NpmAdvisories
    module_function

    # Npm takes no path, and reads the lockfile of the folder it runs in. When it exits 0 its document still lists the
    # advisories below the project's audit-level, which are no offenses
    def analysis(tool, request, _paths)
      Tool::COMMAND.call(tool, request, []).map { |result| result.success? ? result.with(offenses: []) : result }
    end

    # None in the document npm prints when it could not audit
    def offenses(document)
      reached = document.fetch('vulnerabilities', {}).values.flat_map { |package| package.fetch('via') }
      advisories(reached).map { |advisory| offense(advisory) }
    end

    # A string names the package the advisory comes through
    def advisories(reached) = reached.grep(Hash).uniq { |advisory| advisory['source'] }

    def offense(advisory)
      name, range, title, url = advisory.values_at('name', 'range', 'title', 'url')
      Offense.new(tool: 'npm-audit', file: 'package-lock.json', line: nil, rule: url.split('/').last,
                  message: "#{name} #{range}: #{title}")
    end
  end
end
