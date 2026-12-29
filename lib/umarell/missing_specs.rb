# frozen_string_literal: true

require_relative 'command'
require_relative 'offense'
require_relative 'spec_map'

module Umarell
  # Lists the sources that have no spec file where the layout of the project puts one. It reads file names only
  module MissingSpecs
    module_function

    def analysis(_tool, request, paths)
      offenses = SpecMap.for(request.project).missing(paths).map { |source, spec| offense(source, spec) }
      [Result.new(status: 0, stdout: report(offenses), offenses:)]
    end

    def report(offenses)
      return '' if offenses.empty?

      "#{offenses.map { |offense| "#{offense}\n" }.join}Source files without a spec: #{offenses.size}, advisory\n"
    end

    def offense(source, spec)
      Offense.new(tool: 'specs', file: source, line: nil, rule: 'no-spec', message: "no spec file, expected #{spec}")
    end
  end
end
