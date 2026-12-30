# frozen_string_literal: true

require 'yaml'

require_relative 'command'
require_relative 'offense'

module Umarell
  # One recorded HTTP exchange of a VCR cassette: the URI it asked for, the headers it sent and got, and the status
  # it got
  Interaction = Data.define(:uri, :sent, :received, :status) do
    # Raises when the entry has another shape
    def self.parse(entry)
      entry => { request: { uri: String => uri, headers: Hash => sent },
                 response: { headers: Hash => received, status: { code: status } } }
      new(uri:, sent:, received:, status:)
    end

    # True for a header or a URI parameter that carries a credential by its name and holds no placeholder in its place
    def self.unfiltered?(name, values)
      name.match?(self::CREDENTIAL) && !Array(values).all? { |value| value.to_s.match?(self::PLACEHOLDER) }
    end

    # What the exchange holds that a cassette should not, each as a rule and a message
    def problems
      [*credentials, *parameters, *cookies, *failure]
    end

    private

    def credentials
      unfiltered = sent.select { |name, values| self.class.unfiltered?(name, values) }
      unfiltered.keys.map { |name| ['credential-header', "request header #{name} is recorded, filter it"] }
    end

    def parameters
      query = uri[/\?([^#]*)/, 1].to_s.scan(/([^&=]+)=([^&]+)/)
      unfiltered = query.select { |name, value| self.class.unfiltered?(name, value) }
      unfiltered.map { |name, _| ['credential-parameter', "request URI parameter #{name} is recorded, filter it"] }
    end

    def cookies
      received.keys.grep(/\Aset-cookie\z/i).map do |name|
        ['set-cookie', "response header #{name} is recorded, drop it"]
      end
    end

    def failure
      status.to_i.zero? ? [['status-0', 'response status 0, a failed recording']] : []
    end
  end

  # Headers and URI parameters that carry a credential, by name
  Interaction::CREDENTIAL = /\A(proxy-)?authorization\z|\Acookie\z|key|token|secret|signature/i
  # A value that is one placeholder and nothing else, after the scheme of an Authorization header if there is one:
  # <API_KEY>, as VCR's filter_sensitive_data leaves it, or %3CAPI_KEY%3E in a URI
  Interaction::PLACEHOLDER = /\A(?:(?:basic|bearer|token) )?(?:<[^<>]+>|%3C(?:(?!%3[CE]).)+%3E)\z/i

  # Checks VCR cassettes for what should never be committed: credentials, cookies and failed recordings
  module Cassettes
    EMPTY = ['no-interactions', 'no recorded interactions, delete the file'].freeze

    module_function

    def analysis(tool, request, paths)
      offenses = paths.flat_map { |path| offenses(path, File.absolute_path(path, request.project)) }
      [Result.new(status: tool.advisory? || offenses.empty? ? 0 : 1, stdout: report(offenses), offenses:)]
    end

    def report(offenses)
      return '' if offenses.empty?

      "#{offenses.map { |offense| "#{offense}\n" }.join}Cassette offenses: #{offenses.size}\n"
    end

    def offenses(path, file)
      problems(file).uniq.map { |rule, message| Offense.new(tool: 'cassettes', file: path, line: nil, rule:, message:) }
    end

    # Any error: Psych itself raises NoMethodError or ArgumentError on a tag it did not expect
    def problems(file)
      judged(recorded(file))
    rescue StandardError => error
      [['unreadable', "not a cassette umarell can read: #{error.class}"]]
    end

    def judged(interactions)
      interactions.empty? ? [EMPTY] : interactions.flat_map { |entry| Interaction.parse(entry).problems }
    end

    # Loaded as plain data: a cassette of a project umarell does not own must not build objects
    def recorded(file)
      YAML.safe_load_file(file, aliases: true, symbolize_names: true) => { http_interactions: interactions }
      Array(interactions)
    end
  end
end
