# frozen_string_literal: true

require 'digest'

module Umarell
  # Where umarell keeps what a later run can use again
  module CacheFolder
    module_function

    # The place of what a tool made from these inputs, another one when any of them changes. Raises ArgumentError when
    # there is no home folder to put it in
    def path(tool, inputs)
      File.join(home, 'umarell', tool, Digest::SHA256.hexdigest(inputs.map(&:b).join("\0")))
    end

    def home
      folder = ENV.fetch('XDG_CACHE_HOME', '')
      folder.empty? ? File.join(Dir.home, '.cache') : folder
    end
  end
end
