# frozen_string_literal: true

require 'json'
require 'uri'

require_relative 'command'
require_relative 'npm_registries'
require_relative 'offense'

module Umarell
  # One package of package-lock.json: the folder it is installed in, the URL it comes from and its hash
  LockedPackage = Data.define(:folder, :resolved, :integrity) do
    # Nil for what npm does not download by itself: the project, its workspaces, local packages and those bundled
    # inside another one. Npm downloads a package the project itself bundles, and writes its URL
    def self.parse(folder, entry)
      entry => Hash
      return if !folder.include?('node_modules/') || entry[:link] || (entry[:inBundle] && !entry[:resolved])

      resolved, integrity = entry.values_at(:resolved, :integrity).map(&:to_s)
      new(folder:, resolved:, integrity:) unless resolved.start_with?('file:')
    end

    # What is wrong with it, each as a rule and a message. Npm records no hash of a git package
    def problems(registries)
      return insecure_git if resolved.match?(/\Agit[+:]/i)

      origin(registries) + unhashed
    end

    private

    def insecure_git
      resolved.match?(%r{\Agit(\+http)?://}i) ? [insecure] : []
    end

    def origin(registries)
      resolved.empty? ? [] : judged(URI(resolved), registries)
    rescue URI::InvalidURIError
      [insecure]
    end

    def judged(uri, registries)
      return [insecure] unless uri.scheme == 'https'

      registries.serve?(uri) ? [] : [foreign]
    end

    def unhashed
      integrity.empty? ? [['no-integrity', "#{folder} has no integrity hash"]] : []
    end

    def insecure
      ['insecure-url', "#{folder} does not come over a secure connection: #{resolved}"]
    end

    def foreign
      ['foreign-host', "#{folder} comes from #{resolved}: not the npm registry, nor a registry of the project's .npmrc"]
    end
  end

  # Checks that the packages of package-lock.json come from a registry the project chose, over HTTPS and with a hash
  module NpmLockfile
    FILE = 'package-lock.json'
    UNREADABLE = ['unreadable', 'not a lockfile umarell can read'].freeze
    UNSUPPORTED = ['unsupported', 'lockfileVersion 1 has no packages to check, write it with npm 7 or later'].freeze

    # The line that opens an entry, in the indentation npm writes
    ENTRY = /\A {4}(".*"): \{/

    module_function

    def analysis(_tool, request, _paths)
      project = request.project
      text = File.read(File.join(project, FILE), encoding: Encoding::UTF_8).scrub
      offenses = offenses(text, NpmRegistries.of(project))
      [Result.new(status: offenses.empty? ? 0 : 1, stdout: report(offenses), offenses:)]
    end

    def report(offenses)
      return '' if offenses.empty?

      "#{offenses.map { |offense| "#{offense}\n" }.join}Lockfile offenses: #{offenses.size}\n"
    end

    def offenses(text, registries)
      document = JSON.parse(text, symbolize_names: true)
      return [offense(*UNSUPPORTED)] if document in { lockfileVersion: 1 }

      located(packages(document), registries, entry_lines(text))
    rescue JSON::ParserError, NoMatchingPatternError
      [offense(*UNREADABLE)]
    end

    def packages(document)
      document => { packages: Hash => packages }
      packages.filter_map { |folder, entry| LockedPackage.parse(folder.to_s, entry) }
    end

    def located(packages, registries, lines)
      packages.flat_map { |package| package_offenses(package, registries, lines) }
    end

    def package_offenses(package, registries, lines)
      line = lines[JSON.generate(package.folder)]
      package.problems(registries).map { |problem| offense(*problem, line:) }
    end

    # The number of the line that opens each entry, by the entry's name as the file writes it
    def entry_lines(text)
      text.each_line.with_index(1).to_h { |line, number| [line[ENTRY, 1], number] }
    end

    def offense(rule, message, line: nil)
      Offense.new(tool: 'npm-lockfile', file: FILE, line:, rule:, message:)
    end
  end
end
