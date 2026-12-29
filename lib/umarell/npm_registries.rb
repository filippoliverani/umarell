# frozen_string_literal: true

require 'uri'

module Umarell
  # The hosts a package of the project may come from: the npm registry, and the registries the project's .npmrc sets
  NpmRegistries = Data.define(:hosts) do
    def self.of(project)
      new(hosts: [self::PUBLIC, *configured(read(project))])
    end

    # Nothing in a missing file. What it holds is never printed: it can be a token
    def self.read(project)
      File.read(File.join(project, '.npmrc'), encoding: Encoding::UTF_8).scrub
    rescue SystemCallError
      ''
    end

    # Npm reads no registry below the first [section]
    def self.configured(text)
      settings = text.lines.map(&:strip).take_while { |line| !line.start_with?('[') }
      settings.filter_map { |line| host(line[self::KEY, 1].to_s) }
    end

    # The host of a value as npm reads it, without quotes or comment and with its variables; nil when it is no URL
    def self.host(value)
      url = value[/\A(["'])(.*)\1\z/, 2] || value.sub(self::COMMENT, '')
      URI(url.gsub(/\$\{([^}]+)\}/) { |name| ENV.fetch(name[2..-2], name) }).host&.downcase
    rescue URI::InvalidURIError
      nil
    end

    private_class_method :read, :configured, :host

    def serve?(uri)
      hosts.include?(uri.host.to_s.downcase)
    end
  end

  NpmRegistries::PUBLIC = 'registry.npmjs.org'
  # The default registry, or the one of a scope
  NpmRegistries::KEY = /\A(?:@[^:\s=]+:)?registry\s*=\s*(.*)\z/
  # What npm drops from a value without quotes
  NpmRegistries::COMMENT = /\s*(?<!\\)[;#].*/
end
