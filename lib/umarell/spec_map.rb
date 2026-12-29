# frozen_string_literal: true

require_relative 'spec_suite'

module Umarell
  # Which spec files cover which source files, by the folder layout of the project
  class SpecMap
    # Each folder of sources, with where its specs are below the suite's folder
    RAILS_ROOTS = { 'app/' => '', 'lib/' => 'lib/' }.freeze
    GEM_ROOTS = { 'lib/' => '' }.freeze

    def self.for(project = './')
      new(project, File.directory?(File.join(project, 'app')) ? RAILS_ROOTS : GEM_ROOTS, SpecSuite.of(project))
    end

    def initialize(project, roots, suite)
      @project = project
      @roots = roots
      @suite = suite
      @source = /\A(?:#{roots.keys.join('|')}).*\.rb\z/
    end

    def sources(paths)
      paths.grep(@source)
    end

    def given_specs(paths)
      @suite.given(paths)
    end

    # The specs among the paths, and the existing specs of the sources, the deleted ones included
    def specs(paths, deleted = [])
      mapped = sources(paths + deleted).flat_map { |path| candidates(path) }
      (given_specs(paths) + mapped.select { |path| spec?(path) }).uniq.sort
    end

    # The sources without any spec, each with the first place one is looked for
    def missing(paths)
      sources(paths).reject { |path| covered?(path) }.map { |path| [path, candidates(path).first] }
    end

    private

    def candidates(path)
      root = @roots.keys.find { |prefix| path.start_with?(prefix) }
      @suite.specs_of(path.sub(root, @roots.fetch(root)))
    end

    def covered?(source)
      candidates(source).any? { |path| spec?(path) }
    end

    def spec?(path)
      File.file?(File.join(@project, path))
    end
  end
end
