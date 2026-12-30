# frozen_string_literal: true

require_relative 'herb_root'
require_relative 'offense'
require_relative 'project_files'

module Umarell
  # What umarell knows of Herb: the severity that fails herb-lint and the templates it lints, both from .herb.yml, and
  # its JSON
  module HerbConfig
    # The defaults of Herb 0.12.0, which the patterns of the project add to
    INCLUDE = %w[**/*.herb **/*.html.erb **/*.html.herb **/*.html **/*.html+*.erb **/*.rhtml
                 **/*.turbo_stream.erb].freeze
    EXCLUDE = %w[coverage/**/* log/**/* node_modules/**/* storage/**/* tmp/**/* vendor/**/*].freeze
    MATCH = File::FNM_PATHNAME | File::FNM_EXTGLOB | File::FNM_DOTMATCH

    module_function

    # Runs herb-lint once per root, because it takes the root of the first path for all of them
    def analysis(tool, request, paths)
      HerbRoot.groups(request.project, paths).map do |root, group|
        root.from_project(Tool::COMMAND.call(in_root(tool, root), request, root.names(group)).first)
      end
    end

    # The row as it runs for a root. From a folder below its root herb-lint prints wrong file names
    def in_root(tool, root)
      row = tool.with(options: tool.options + options(root))
      root.project? ? row : row.with(command_options: ->(_request) { { chdir: root.folder } })
    end

    # Lists what fails the run and nothing else, unless the project says what to list
    def options(root)
      linter = section(root.config, 'linter')
      linter['logLevel'] ? [] : ['--log-level', (linter['failLevel'] || 'error').to_s]
    end

    # The selected templates Herb would lint, or the project folder, which Herb searches itself and fails on when it
    # finds no template there
    def paths(request, selected)
      project = request.project
      return whole(project) if request.whole_project?

      HerbRoot.groups(project, selected).flat_map { |root, group| lintable(root, group) }
    end

    def whole(project)
      lintable(HerbRoot.holding(project, '.'), ProjectFiles.tracked(project)).any? ? ['.'] : []
    end

    # The paths Herb lints. One it excludes, given by name, makes it check none of them and exit 0
    def lintable(root, paths)
      document = root.config
      included = INCLUDE + patterns(document, 'include')
      excluded = EXCLUDE + patterns(document, 'exclude')
      paths.select { |path| linted?(root.name(path), included, excluded) }
    end

    def linted?(name, included, excluded) = matches?(included, name) && !matches?(excluded, name)

    # Herb takes the name of a folder, and a pattern that ends in /**, for everything below it
    def patterns(document, key)
      given = %w[files linter].flat_map { |name| Array(section(document, name)[key]).grep(String) }
      given + given.map { |pattern| File.join(pattern, '**/*') }
    end

    def matches?(patterns, name)
      patterns.any? { |pattern| File.fnmatch?(pattern, name, MATCH) }
    end

    def offenses(document)
      document.fetch('offenses').map do |offense|
        Offense.new(tool: 'herb-lint', file: offense['filename'], line: offense.dig('location', 'start', 'line'),
                    rule: offense['code'], message: offense['message'])
      end
    end

    def section(document, name)
      value = document[name]
      value.is_a?(Hash) ? value : {}
    end
  end
end
