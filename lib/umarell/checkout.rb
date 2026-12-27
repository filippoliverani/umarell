# frozen_string_literal: true

require 'pathname'

require_relative 'git'

module Umarell
  # What a sandbox takes from the project: the files to copy and the folders to link
  Checkout = Data.define(:root, :copy, :link) do
    # True when a copy, if there is one, has the size, time and mode of the original
    def self.same?(copied, original)
      File.file?(copied) && [copied, original].map { |path| File.stat(path) }
                                              .map { |stat| [stat.size, stat.mtime, stat.mode] }.uniq.one?
    end

    def self.sandboxed?(path)
      path.start_with?('tmp/mutants/')
    end

    # The files git knows or would add, plus the ignored ones the settings name, without the sandboxes themselves
    def files
      (listed + Dir.glob(['.git', *copy], base: root)).uniq.select { |file| file?(file) }
    end

    # The links to a folder of the project, each with the path of that folder. One that leads outside is left out:
    # a write through it would not stay in the copy
    def linked_folders
      links = listed.select { |path| linked_folder?(path) }
      links.to_h { |path| [path, destination(path)] }.reject { |_link, folder| folder.start_with?('..') }
    end

    # The folders to link that hold none of the copied files: a write to a copy would go through the link.
    # A folder inside another linked one is there already
    # A file name can be invalid text, which a pattern refuses to match until it is scrubbed
    def folders(files)
      outermost_links.select { |folder| File.exist?(absolute(folder)) }.reject do |folder|
        "#{files.join("\0")}\0".scrub.match?(%r{(\A|\0)#{Regexp.escape(folder)}[/\0]})
      end
    end

    def absolute(path)
      File.join(root, path)
    end

    private

    def listed
      Git.list('ls-files', '-z', '--cached', '--others', '--exclude-standard', chdir: root)
    end

    def destination(link)
      Pathname(absolute(link)).realpath.relative_path_from(Pathname(root).realpath).to_s
    end

    def outermost_links
      folders = link.map { |folder| Pathname(folder).cleanpath }
      folders.reject { |folder| folder.ascend.drop(1).intersect?(folders) }.map(&:to_s)
    end

    def file?(path)
      !Checkout.sandboxed?(path) && File.file?(absolute(path))
    end

    def linked_folder?(path)
      place = absolute(path)
      !Checkout.sandboxed?(path) && File.symlink?(place) && File.directory?(place)
    end
  end
end
