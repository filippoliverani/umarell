# frozen_string_literal: true

module Umarell
  # The reek configuration umarell brings to a Rails application that has none
  module ReekDefaults
    CONFIG = File.expand_path('../../config/rails/reek.yml', __dir__)

    module_function

    # Nothing when reek, which looks from the current directory too, finds a configuration
    def options(request)
      return [] unless request.rails?

      require 'reek/configuration/configuration_file_finder'
      Reek::Configuration::ConfigurationFileFinder.find ? [] : ['--config', CONFIG]
    end
  end
end
