# frozen_string_literal: true

require 'pathname'
require 'yaml'

module Umarell
  # The folder herb-lint takes as its root for some paths of a project. It reads .herb.yml there, matches its patterns
  # against names that start there, and prints such names
  HerbRoot = Data.define(:folder, :project) do
    # The roots of the paths, each with its own. The project comes first: a line in the output introduces the others
    def self.groups(project, paths)
      paths.group_by { |path| holding(project, path) }.partition { |root, _paths| root.project? }.flatten(1)
    end

    def self.holding(project, path)
      project = File.expand_path(project)
      new(folder: find(File.expand_path(path, project)) || project, project:)
    end

    # The nearest folder with a .herb.yml, or the nearest one with a mark. None leaves the folder herb-lint runs in
    def self.find(path)
      folders = Pathname(File.directory?(path) ? path : File.dirname(path)).ascend.to_a
      nearest(folders, [self::CONFIG]) || nearest(folders, self::MARKS)
    end

    def self.nearest(folders, names)
      folders.find { |folder| Dir.glob(names, File::FNM_DOTMATCH, base: folder).any? }&.to_s
    end

    def project? = folder == project

    # Empty for a broken file, which herb-lint reports itself
    def config
      document = YAML.safe_load_file(File.join(folder, self.class::CONFIG))
      document.is_a?(Hash) ? document : {}
    rescue Psych::Exception, SystemCallError
      {}
    end

    # The name Herb gives a path of the project
    def name(path)
      Pathname(File.expand_path(path, project)).relative_path_from(folder).to_s
    end

    def names(paths) = paths.map { |path| name(path) }

    # The result with its offenses named from the project, and a line that says where the names herb-lint printed start
    def from_project(result)
      return result if project?

      start = Pathname(folder).relative_path_from(project)
      result.with(stdout: "File names below start from #{start}\n#{result.stdout}",
                  offenses: result.offenses.map { |offense| offense.with(file: project_name(offense.file)) })
    end

    private

    def project_name(name)
      File.expand_path(name, folder).delete_prefix("#{project}/")
    end
  end

  HerbRoot::CONFIG = '.herb.yml'
  # What marks a root for Herb 0.12.0 when no folder above has a .herb.yml
  HerbRoot::MARKS = %w[.git .herb Gemfile package.json Rakefile README.md *.gemspec config/application.rb].freeze
end
