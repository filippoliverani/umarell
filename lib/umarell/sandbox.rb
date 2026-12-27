# frozen_string_literal: true

require 'fileutils'

require_relative 'checkout'
require_relative 'command'

module Umarell
  # A copy of the project one worker mutates and runs specs in, so the checkout is never written
  class Sandbox
    # One sandbox per worker the settings ask for
    def self.all(settings, root: Dir.pwd)
      checkout = Checkout.new(root:, copy: settings.copy, link: settings.link)
      (1..settings.workers).map { |number| new(number.to_s, checkout, settings.env) }
    end

    def initialize(number, checkout, variables)
      @number = number
      @checkout = checkout
      @variables = variables
    end

    def path
      @path ||= @checkout.absolute("tmp/mutants/#{@number}")
    end

    # parallel_tests names the first database without a number
    def env
      { 'COVERAGE' => nil, 'SPEC_OPTS' => nil, 'TEST_ENV_NUMBER' => @number.sub(/\A1\z/, '') }.merge(@variables)
    end

    # Makes the copy equal to the checkout, touching only what differs
    def sync
      files = @checkout.files
      links = links_beside(files)
      prune(files + links.keys)
      fill(files, links)
    end

    # Runs a command in the copy
    def run(name, *arguments)
      Command.new(name, arguments, environment: env, chdir: path).run
    end

    def mutate(relative, source)
      File.write(inside(relative), source)
    end

    def restore(relative)
      FileUtils.cp(@checkout.absolute(relative), clear(relative), preserve: true)
    end

    private

    def inside(relative)
      File.join(path, relative)
    end

    # The sandbox keeps its own tmp, where a test run leaves its caches
    def prune(kept)
      (Dir.glob('**/*', File::FNM_DOTMATCH, base: path) - kept).each do |entry|
        copied = inside(entry)
        next if entry.start_with?('tmp/') || (File.directory?(copied) && !File.symlink?(copied))

        File.delete(copied)
      end
    end

    # Where each link of the copy leads: a folder the settings name to the checkout, a link the project has to the
    # copy of its folder
    def links_beside(files)
      own = @checkout.linked_folders.transform_values { |folder| inside(folder) }
      @checkout.folders(files + own.keys).to_h { |folder| [folder, @checkout.absolute(folder)] }.merge(own)
    end

    def fill(files, links)
      files.each { |file| restore(file) unless Checkout.same?(inside(file), @checkout.absolute(file)) }
      links.each { |place, target| link(place, target) }
    end

    def link(place, target)
      destination = inside(place)
      return if File.symlink?(destination) && File.readlink(destination) == target

      FileUtils.ln_sf(target, clear(place))
    end

    # Makes room for an entry whose place a folder may hold; returns where it goes
    def clear(relative)
      destination = inside(relative)
      FileUtils.rm_rf(destination) if File.directory?(destination) || File.symlink?(destination)
      FileUtils.mkdir_p(File.dirname(destination))
      destination
    end
  end
end
