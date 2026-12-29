# frozen_string_literal: true

require 'tmpdir'

describe Umarell::SpecMap do
  subject(:map) { described_class.for('./') }

  around do |example|
    Dir.mktmpdir { |dir| Dir.chdir(dir) { example.run } }
  end

  context 'with a Rails application' do
    before { FileUtils.mkdir('app') }

    it 'returns the changed specs together with the spec covering each changed source' do
      write_files('spec/services/tax_service_spec.rb' => '')

      expect(map.specs(['app/services/tax_service.rb', 'spec/models/order_spec.rb', 'spec/rails_helper.rb']))
        .to eq(['spec/models/order_spec.rb', 'spec/services/tax_service_spec.rb'])
    end

    it 'looks for the spec of a lib file under spec/lib' do
      write_files('spec/lib/db_spec.rb' => '')

      expect(map.specs(['lib/db.rb'])).to eq(['spec/lib/db_spec.rb'])
    end

    it 'looks for the spec of a controller under both spec/controllers and spec/requests' do
      write_files('spec/controllers/users_controller_spec.rb' => '', 'spec/requests/users_controller_spec.rb' => '')

      expect(map.specs(['app/controllers/users_controller.rb']))
        .to eq(['spec/controllers/users_controller_spec.rb', 'spec/requests/users_controller_spec.rb'])
    end

    it 'looks for the request spec of a controller under the name rspec-rails gives it' do
      write_files('spec/requests/users_spec.rb' => '', 'spec/requests/admin/users_spec.rb' => '')

      expect(map.specs(['app/controllers/users_controller.rb', 'app/controllers/admin/users_controller.rb']))
        .to eq(['spec/requests/admin/users_spec.rb', 'spec/requests/users_spec.rb'])
    end

    it 'keeps the spec a deleted source left behind' do
      write_files('spec/services/gone_service_spec.rb' => '')

      expect(map.specs([], ['app/services/gone_service.rb'])).to eq(['spec/services/gone_service_spec.rb'])
    end

    it 'looks for the tests of app and lib files below test' do
      write_files('test/models/post_test.rb' => '', 'test/controllers/posts_controller_test.rb' => '',
                  'test/lib/db_test.rb' => '')

      expect(map.specs(['app/models/post.rb', 'app/controllers/posts_controller.rb', 'lib/db.rb']))
        .to eq(['test/controllers/posts_controller_test.rb', 'test/lib/db_test.rb', 'test/models/post_test.rb'])
    end

    it 'leaves out a source with no matching spec' do
      expect(map.specs(['app/services/tax_service.rb', 'config/ci.rb'])).to eq([])
    end

    it 'names the sources without a spec and where it would be' do
      write_files('spec/models/post_spec.rb' => '', 'spec/requests/posts_controller_spec.rb' => '')

      expect(map.missing(['app/models/post.rb', 'app/models/tag.rb', 'app/controllers/posts_controller.rb']))
        .to eq([['app/models/tag.rb', 'spec/models/tag_spec.rb']])
    end

    it 'selects the Ruby files under the source folders' do
      expect(map.sources(['app/a.rb', 'lib/b.rb', 'lib/tasks/c.rake', 'config/d.rb', 'spec/a_spec.rb']))
        .to eq(['app/a.rb', 'lib/b.rb'])
    end
  end

  it 'maps lib/x.rb to spec/x_spec.rb without an app folder' do
    write_files('spec/x_spec.rb' => '', 'spec/lib/x_spec.rb' => '')

    expect(map.specs(['lib/x.rb'])).to eq(['spec/x_spec.rb'])
  end

  it 'maps lib/x.rb to both minitest names in a project with a test folder' do
    write_files('test/x_test.rb' => '', 'test/test_x.rb' => '')

    expect(map.specs(['lib/x.rb'])).to eq(['test/test_x.rb', 'test/x_test.rb'])
  end

  it 'does not take test/test_helper.rb for a spec' do
    write_files('test/x_test.rb' => '')

    expect(map.specs(['test/test_helper.rb', 'test/x_test.rb'])).to eq(['test/x_test.rb'])
  end

  it 'keeps to the spec folder in a project that also has a test folder' do
    write_files('spec/x_spec.rb' => '', 'test/x_test.rb' => '')

    expect(map.specs(['lib/x.rb'])).to eq(['spec/x_spec.rb'])
  end
end
