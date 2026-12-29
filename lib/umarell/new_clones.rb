# frozen_string_literal: true

require 'tmpdir'

require_relative 'binary'
require_relative 'changes'
require_relative 'command'
require_relative 'jscpd_defaults'
require_relative 'offense'

module Umarell
  # The duplicated blocks the selected files have now and the base lacks. Jscpd does the comparison itself
  module NewClones
    # What jscpd names its JSON, which it writes to a folder and never prints
    REPORT = 'jscpd-report.json'
    # The first version measured to find every clone while it compares with a ref
    MINIMUM = Gem::Version.new('5.5.0')

    module_function

    def analysis(tool, request, paths)
      project = request.project
      require_minimum(tool.binary, project)
      changes = Changes.new(request.base, chdir: project)
      offenses = among(paths, tool.offenses(report(tool, request, changes.merge_base)))
      [Result.new(status: 0, stdout: text(offenses, changes.base_ref), offenses:)]
    end

    # Raises when the installed jscpd is older, as when there is none
    def require_minimum(binary, project)
      printed = Command.new(binary.program(project), ['--version'], chdir: project).run.stdout
      return if Gem::Version.new(printed[/\d+\.\d+\.\d+/] || '0') >= MINIMUM

      raise MissingBinary, "#{binary.name} #{MINIMUM} or newer is not installed: #{binary.install_page}"
    end

    # The offenses in these files, by file, then line
    def among(paths, offenses)
      offenses.select { |offense| paths.include?(offense.file) }
              .sort_by { |offense| offense.to_h.values_at(:file, :line) }
    end

    def report(tool, request, base)
      Dir.mktmpdir('umarell-jscpd') do |folder|
        options = [*tool.options, *JscpdDefaults.config_options(request.project, folder),
                   '--output', folder, '--baseline-from-ref', base]
        tool.with(options:).command(request, ['.']).run.checked
        File.read(File.join(folder, REPORT), encoding: Encoding::UTF_8)
      end
    end

    def text(offenses, base_ref)
      lines = offenses.map { |offense| "#{offense}\n" }
      return '' if lines.empty?

      "#{lines.join}Duplicated blocks added since #{base_ref}: #{lines.size}, advisory\n"
    end

    def offenses(document) = document.fetch('duplicates').flat_map { |clone| sides(clone) }

    # One offense at each side of a clone, pointing at the other
    def sides(clone)
      places = clone.fetch_values('firstFile', 'secondFile').map { |side| side.fetch_values('name', 'start') }
      rule, size = clone.fetch_values('kind', 'lines')
      places.zip(places.reverse).map do |(file, line), other|
        Offense.new(tool: 'jscpd', file:, line:, rule:, message: "#{size} lines repeated in #{other.join(':')}")
      end
    end
  end
end
