# frozen_string_literal: true

module Umarell
  # The reek configuration umarell brings to a project that has none
  module ReekDefaults
    CONFIGS = File.expand_path('../../config', __dir__)

    module_function

    # Nothing when reek, which looks from the current directory too, finds a configuration
    def options(request)
      require 'reek/configuration/configuration_file_finder'
      return [] if Reek::Configuration::ConfigurationFileFinder.find

      ['--config', File.join(CONFIGS, request.rails? ? 'rails' : 'ruby', 'reek.yml')]
    end
  end
end
