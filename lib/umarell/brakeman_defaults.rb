# frozen_string_literal: true

require 'yaml'

module Umarell
  # The confidence level umarell brings to a project whose brakeman configuration sets none
  module BrakemanDefaults
    module_function

    # A flag wins over the file, so -w2 stays out when the file sets the level. -q is then there only to follow the
    # arguments of .umarell.yml: --ensure-latest takes what comes next as its number of days, the path too
    def options(request)
      settings(request.project).key?(:min_confidence) ? ['-q'] : ['-w2']
    end

    def settings(project)
      require 'brakeman'
      path = Brakeman.config_file(nil, project)
      path ? read(path) : {}
    end

    # The files brakeman takes its configuration from when a project has none
    def shared_files
      require 'brakeman'
      Brakeman::CONFIG_FILES.select { |path| File.file?(path) && File.readable?(path) }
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
