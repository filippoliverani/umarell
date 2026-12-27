# frozen_string_literal: true

require 'pathname'

module Umarell
  # The files and folders named on the command line
  NamedPaths = Data.define(:paths) do
    def missing
      paths.reject { |path| File.exist?(path) }
    end

    # The folder a whole-project run is about: the only path, when it is a folder, or the default without paths
    def folder(default)
      first, *others = paths
      return default unless first

      first if others.empty? && File.directory?(first)
    end

    # Every named file, and every file under a named folder
    def files
      paths.flat_map { |path| File.directory?(path) ? Pathname(path).glob('**/*').map(&:to_s) : path }
           .select { |path| File.file?(path) }.uniq
    end
  end
end
