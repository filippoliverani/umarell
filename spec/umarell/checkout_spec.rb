# frozen_string_literal: true

require 'tmpdir'

describe Umarell::Checkout do
  describe '#folders' do
    # macOS refuses to create such a file, so the name is passed as git on Linux would list it
    it 'links a folder when a copied file name is not valid UTF-8' do
      Dir.mktmpdir do |root|
        %w[vendor log].each { |folder| Dir.mkdir(File.join(root, folder)) }
        checkout = described_class.new(root:, copy: [], link: %w[vendor log])

        expect(checkout.folders(["app/caf\xE9.rb", 'log/test.log'])).to eq(['vendor'])
      end
    end
  end
end
