# frozen_string_literal: true

module Umarell
  # Which spec files cover which source files, by the folder layout of the project
  class SpecMap
    RAILS_ROOTS = { 'app/' => 'spec/', 'lib/' => 'spec/lib/' }.freeze
    GEM_ROOTS = { 'lib/' => 'spec/' }.freeze
    SPEC = %r{\Aspec/(.*/)?[^/]*_spec\.rb\z}

    def self.for(project = './')
      new(project, File.directory?(File.join(project, 'app')) ? RAILS_ROOTS : GEM_ROOTS)
    end

    def self.given_specs(paths)
      paths.grep(SPEC)
    end

    def initialize(project, roots)
      @project = project
      @roots = roots
      @source = /\A(?:#{roots.keys.join('|')}).*\.rb\z/
    end

    def sources(paths)
      paths.grep(@source)
    end

    # The specs among the paths, and the existing specs of the sources, the deleted ones included
    def specs(paths, deleted = [])
      mapped = sources(paths + deleted).flat_map { |path| candidates(path) }
      (self.class.given_specs(paths) + mapped.select { |path| spec?(path) }).uniq.sort
    end

    private

    def candidates(path)
      root = @roots.keys.find { |prefix| path.start_with?(prefix) }
      spec = path.sub(root, @roots.fetch(root)).sub(/\.rb\z/, '_spec.rb')
      [spec, spec.sub(%r{\Aspec/controllers/}, 'spec/requests/')]
    end

    def spec?(path)
      File.file?(File.join(@project, path))
    end
  end
end
