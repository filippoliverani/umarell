# frozen_string_literal: true

require_relative 'changes'
require_relative 'config'
require_relative 'project_files'
require_relative 'spec_map'

module Umarell
  # A tool has nothing to check, and is skipped with the message as the reason
  class NothingToCheck < StandardError; end

  # What one tool is pointed at for one request: paths, or the reason it has nothing to check
  Target = Data.define(:paths, :skip_reason) do
    def self.of(paths, empty: 'no supported files')
      new(paths:, skip_reason: (empty if paths.empty?))
    end

    def self.none(reason)
      new(paths: [], skip_reason: reason)
    end

    # Itself, for the caller that can only go on with something to check
    def checked
      skip_reason ? raise(NothingToCheck, skip_reason) : self
    end
  end

  # One function per kind of target a tool row can name
  module Targets
    WORKFLOWS = '.github/workflows/*.{yml,yaml}'
    AUTOMATION = [WORKFLOWS, '.github/dependabot.{yml,yaml}', '.github/actions/**/action.{yml,yaml}'].freeze

    module_function

    def files(pattern = '*')
      ->(request) { Target.of(request.paths(pattern)) }
    end

    # The whole project, whatever files are selected
    def project(request) = Target.of([request.project])

    # Bundler-audit reads the lockfile, so under a selection it runs when the lockfile is part of it
    def locked_project(request)
      return project(request) if request.whole_project? || relative(request.files).include?('Gemfile.lock')

      Target.none('Gemfile.lock is not among the selected files')
    end

    def rails_app(request)
      request.rails? ? project(request) : Target.none('not a Rails application: no app folder')
    end

    # A limit holds for the tree a change leaves, whatever files it touched
    def limited_project(request)
      request.config.limits.empty? ? Target.none('no limit set in .umarell.yml') : project(request)
    end

    # The selected files, in the paths git and Qlty name them with
    def selected(request)
      return Target.none('runs only on selected files') if request.whole_project?

      Target.of(relative(request.files).select { |path| File.file?(path) })
    end

    # The selected files, and .umarell.yml when the selection deleted it
    def suppressions(request)
      target = selected(request)
      request.limits_deleted? ? Target.of([*target.paths, Config::FILE]) : target
    end

    def smell_sources(request)
      configured = File.file?(File.join(request.project, '.qlty/qlty.toml'))
      return Target.none('no .qlty/qlty.toml') unless request.whole_project? || configured

      selected(request)
    end

    # The cassettes among the selected files, or every one git does not ignore
    def cassettes(request)
      files = request.files.select { |path| ProjectFiles.cassette?(path) }
      Target.of(request.whole_project? ? ProjectFiles.cassettes(request.project) : files, empty: 'no cassettes')
    end

    # Without paths undercover takes every change since the base
    def coverage(request)
      return Target.of(request.files) unless request.whole_project?

      Changes.new(request.base).files.empty? ? Target.none('no changed files') : Target.of([request.project])
    end

    # The changed sources and the specs that cover them, or those among the given paths
    def mutants(request)
      map = SpecMap.for(request.project)
      files = request.files
      return mutation_paths(map.sources(files), map.given_specs(files)) unless request.whole_project?

      changed_mutants(map, Changes.new(request.base))
    end

    def changed_mutants(map, changes)
      files = changes.files
      mutation_paths(map.sources(files), map.specs(files, changes.deleted))
    end

    def mutation_paths(sources, specs)
      return Target.none('no changed source files') if sources.empty?

      specs.empty? ? Target.none('no specs to run the mutants against') : Target.of(sources + specs)
    end

    # Paths in the form git prints them, relative to the current directory
    def relative(paths)
      paths.map { |path| File.expand_path(path).delete_prefix("#{Dir.pwd}/") }
    end

    # The files to scan for secrets: the selected ones, or on the whole project the ones changed since the base
    def secrets(request)
      return Target.of(request.files) unless request.whole_project?

      Target.of(Changes.new(request.base, chdir: request.project).files, empty: 'no changed files')
    end

    def shell_scripts(request)
      return Target.of(ProjectFiles.shell_scripts(request.project)) if request.whole_project?

      Target.of(request.files.select { |path| ProjectFiles.shell_script?(path) })
    end

    def dockerfiles(request)
      whole = request.whole_project?
      paths = whole ? ProjectFiles.dockerfiles(request.project) : matching(request, ProjectFiles::DOCKERFILES)
      Target.of(paths.reject { |path| path.end_with?('.dockerignore') })
    end

    def workflows(request) = Target.of(github_files(request, [WORKFLOWS]))

    def github_automation(request) = Target.of(github_files(request, AUTOMATION))

    def github_files(request, patterns)
      return Dir.glob(patterns, base: request.project).sort if request.whole_project?

      patterns.flat_map { |pattern| matching(request, pattern, File::FNM_PATHNAME) }
    end

    # The selected files whose path matches. With FNM_PATHNAME a pattern matches as in Dir.glob
    def matching(request, pattern, flags = 0)
      relative(request.files).select { |path| File.fnmatch?(pattern, path, File::FNM_EXTGLOB | flags) }
    end
  end
end
