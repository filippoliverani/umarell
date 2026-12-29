# frozen_string_literal: true

require_relative 'changes'
require_relative 'git'

module Umarell
  # How the files of one kind are told apart and found in a project: cassettes, shell scripts, Dockerfiles,
  # scripts and stylesheets
  module ProjectFiles
    # The first line of a sh or bash script, for git grep and for Ruby
    SHEBANG = '^#!.*[/ ](ba)?sh( |$)'
    DOCKERFILES = 'Dockerfile*'
    # The key every VCR cassette starts with, for git grep and for Ruby
    CASSETTE = '^http_interactions:'
    YAML_FILES = %w[*.yml *.yaml].freeze
    # What biome lints, for git ls-files and for File.fnmatch?
    WEB_SOURCES = %w[*.js *.mjs *.cjs *.jsx *.ts *.mts *.cts *.tsx *.css *.scss].freeze

    module_function

    # Two searches, because --untracked adds new files and leaves out a tracked one that matches an ignore pattern
    def cassettes(project)
      [[], ['--untracked']].flat_map { |scope| grep_cassettes(project, *scope) }.uniq.sort
    end

    # -G overrides the pattern type the user's git configuration can set
    def grep_cassettes(project, *scope)
      Git.grep('-G', *scope, '-e', CASSETTE, '--', *YAML_FILES, Changes::WITHOUT_VENDORED_GEMS, chdir: project)
    end

    def cassette?(path)
      YAML_FILES.any? { |pattern| File.fnmatch?(pattern, path, File::FNM_DOTMATCH) } && File.file?(path) &&
        File.foreach(path, mode: 'rb').any? { |line| line.match?(CASSETTE) }
    end

    # git grep matches any line of a file
    def shell_scripts(project)
      Git.grep('-IE', SHEBANG, chdir: project)
         .select { |path| shell_script?(File.join(project, path)) }
    end

    def shell_script?(path)
      File.file?(path) && File.open(path, 'rb', &:gets).to_s.match?(SHEBANG)
    end

    def dockerfiles(project) = tracked(project, DOCKERFILES)

    def web_sources(project) = tracked(project, *WEB_SOURCES)

    # The files git tracks, without those deleted from the disk
    def tracked(project, *patterns)
      Git.list('ls-files', '-z', '--', *patterns, chdir: project)
         .select { |path| File.file?(File.join(project, path)) }
    end

    def web_source?(path)
      WEB_SOURCES.any? { |pattern| File.fnmatch?(pattern, path, File::FNM_DOTMATCH) }
    end
  end
end
