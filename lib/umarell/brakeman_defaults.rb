# frozen_string_literal: true

require 'yaml'

module Umarell
  # The confidence level umarell brings to a project whose brakeman configuration sets none
  module BrakemanDefaults
    module_function

    # A flag wins over the file, so there is none when the file sets the level
    def options(request)
      settings(request.project).key?(:min_confidence) ? [] : ['-w2']
    end

    def settings(project)
      require 'brakeman'
      path = Brakeman.config_file(nil, project)
      path ? read(path) : {}
    end

    # Empty for a broken file, which brakeman reports itself
    def read(path)
      document = YAML.safe_load_file(path, permitted_classes: [Symbol], symbolize_names: true)
      document.is_a?(Hash) ? document : {}
    rescue Psych::Exception
      {}
    end
  end
end
