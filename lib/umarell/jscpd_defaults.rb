# frozen_string_literal: true

require 'json'

module Umarell
  # What umarell brings to jscpd where the project's configuration says nothing
  module JscpdDefaults
    # The flags of each default, by the name jscpd's configuration gives the setting: a flag wins over the file
    FLAGS = {
      'minTokens' => %w[--min-tokens 100], 'format' => %w[--format erb,markup,css,scss],
      'ignore' => ['--ignore', '**/*.svg,**/*.xml']
    }.freeze
    # The settings that break the row, by both names jscpd reads: they rename the report, make jscpd exit
    # with an error, put absolute paths in the report or have jscpd look for dead code instead
    UNUSABLE = %w[
      absolute baseline deadCode dead-code failOnEmpty fail-on-empty failOnNewClones fail-on-new-clones
      reportName report-name
    ].freeze
    # The files of the default formats, for File.fnmatch?
    SOURCES = %w[*.erb *.rhtml *.html *.htm *.xhtml *.css *.scss].freeze

    module_function

    def options(request)
      config = config(request.project)
      FLAGS.reject { |key, _flags| config.key?(key) }.values.flatten
    end

    # The flag that has jscpd read a copy of the project's configuration, in this folder, without the unusable settings.
    # Only for a project with one: jscpd exits 1 on a mistyped value in a file it is given, and warns in one it finds
    def config_options(project, folder)
      config = config(project)
      return [] unless UNUSABLE.intersect?(config.keys)

      file = File.join(folder, 'config.json')
      File.write(file, JSON.generate(config.except(*UNUSABLE)))
      ['--config', file]
    end

    # The templates and stylesheets among the selected files, or all of them when the project names the formats
    def paths(request, selected)
      config(request.project).key?('format') ? selected : selected.select { |path| source?(path) }
    end

    def source?(path)
      SOURCES.any? { |pattern| File.fnmatch?(pattern, path, File::FNM_DOTMATCH) }
    end

    # Read from where jscpd reads it. A file umarell cannot read sets nothing: jscpd reports it
    def config(project)
      file = File.join(project, '.jscpd.json')
      File.exist?(file) ? read(file) : settings(read(File.join(project, 'package.json'))['jscpd'])
    end

    def settings(value) = value.is_a?(Hash) ? value : {}

    def read(file)
      settings(JSON.parse(File.read(file, encoding: Encoding::UTF_8)))
    rescue JSON::ParserError, SystemCallError
      {}
    end
  end
end
