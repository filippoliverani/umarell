# frozen_string_literal: true

require 'yaml'

module Umarell
  # The glob a project sets for erb_lint, which erb_lint applies to folders and not to the files it is given
  module ErbLintGlob
    # In the order erb_lint looks for them, in the current directory
    CONFIGS = %w[.erb_lint.yml .erb-lint.yml].freeze

    module_function

    def config
      CONFIGS.find { |path| File.exist?(path) }
    end

    # Nil when the project sets none. Erb_lint does not take the key from a file named in inherit_from
    def pattern
      settings = read(config)
      glob = settings['glob'] || settings[:glob]
      glob if glob.is_a?(String) && !glob.empty?
    end

    # Empty for a broken file, which erb_lint reports itself
    def read(path)
      document = path && YAML.safe_load_file(path, permitted_classes: [Regexp, Symbol])
      document.is_a?(Hash) ? document : {}
    rescue Psych::Exception, SystemCallError
      {}
    end
  end
end
