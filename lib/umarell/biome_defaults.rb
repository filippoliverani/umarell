# frozen_string_literal: true

require 'pathname'

require_relative 'project_files'

module Umarell
  # What umarell brings to a project that has no Biome configuration
  module BiomeDefaults
    CONFIGS = %w[biome.json biome.jsonc .biome.json .biome.jsonc].freeze

    module_function

    # A flag wins over the file, so there is none when the project has one
    def options(request)
      configured?(request.project) ? [] : ['--css-parse-tailwind-directives=true']
    end

    # The scripts and stylesheets of the project, or those among the selected files
    def paths(request, selected)
      project = request.project
      kept(project, request.whole_project? ? ProjectFiles.web_sources(project) : web_sources(selected))
    end

    # Without the vendored files, unless the project's configuration chooses the files
    def kept(project, paths)
      configured?(project) ? paths : paths.reject { |path| path.start_with?('vendor/') }
    end

    def web_sources(paths) = paths.select { |path| ProjectFiles.web_source?(path) }

    # Biome looks for its configuration in the folders above the project too
    def configured?(project)
      Pathname(File.expand_path(project)).ascend.any? { |folder| Dir.glob(CONFIGS, base: folder).any? }
    end
  end
end
