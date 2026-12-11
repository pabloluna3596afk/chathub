# frozen_string_literal: true

require 'rails_helper'

RSpec.describe InstallationConfig do
  subject(:installation_config) { described_class.new(name: 'INSTALLATION_NAME') }

  it { is_expected.to validate_presence_of(:name) }

  describe 'global config cache' do
    let(:config_name) { 'CACHE_TEST_CONFIG' }
    let(:config) { create(:installation_config, name: config_name, value: 'original') }

    before { GlobalConfig.clear_cache }

    it 'replaces a cached miss when a setting is created' do
      expect(GlobalConfig.get_value(config_name)).to be_nil

      config

      expect(GlobalConfig.get_value(config_name)).to eq('original')
    end

    it 'invalidates a value change after commit even when a later save only updates the lock' do
      expect(GlobalConfig.get_value(config.name)).to eq('original')

      described_class.transaction do
        config.update!(value: 'updated')
        config.update!(locked: false)

        expect(GlobalConfig.get_value(config_name)).to eq('original')
      end

      expect(GlobalConfig.get_value(config_name)).to eq('updated')
    end

    it 'deletes only the changed key without scanning Redis', :real_redis do
      GlobalConfig.get_value(config.name)
      expect(GlobalConfig).not_to receive(:clear_cache)
      Redis::Alfred.with do |connection|
        expect(connection).not_to receive(:scan_each)
        expect(connection).to receive(:del).with("#{GlobalConfig::VERSION}:#{GlobalConfig::KEY_PREFIX}:#{config_name}").and_call_original
      end
      expect(GlobalConfig).to receive(:invalidate_cache).with(config_name).and_call_original

      config.update!(value: 'updated')

      expect(GlobalConfig.get_value(config_name)).to eq('updated')
    end

    it 'keeps the cached value when only the lock changes' do
      GlobalConfig.get_value(config.name)

      config.update!(locked: false)

      expect(described_class).not_to receive(:find_by)
      expect(GlobalConfig.get_value(config_name)).to eq('original')
    end

    it 'keeps the cached value when a change is rolled back' do
      GlobalConfig.get_value(config.name)

      described_class.transaction do
        config.update!(value: 'updated')
        raise ActiveRecord::Rollback
      end

      expect(described_class).not_to receive(:find_by)
      expect(GlobalConfig.get_value(config_name)).to eq('original')
    end

    it 'invalidates the previous and new cache entries when a setting is renamed' do
      new_name = 'RENAMED_CACHE_TEST_CONFIG'
      GlobalConfig.get(config.name, new_name)

      config.update!(name: new_name)

      expect(GlobalConfig.get_value(config_name)).to be_nil
      expect(GlobalConfig.get_value(new_name)).to eq('original')
    end

    it 'invalidates the persisted name when a setting with an unsaved name change is deleted' do
      GlobalConfig.get_value(config.name)

      config.name = 'UNSAVED_CACHE_TEST_CONFIG'
      config.destroy!

      expect(GlobalConfig.get_value(config_name)).to be_nil
    end
  end

  describe 'new record defaults' do
    it 'initializes serialized_value with indifferent access' do
      expect(installation_config.serialized_value).to eq({}.with_indifferent_access)
    end

    it 'returns nil for value before assignment' do
      expect(installation_config.value).to be_nil
    end
  end

  describe 'encrypted config cache' do
    %w[PAYPHONE_TOKEN PAYPHONE_BOX_TOKEN].each do |config_name|
      it "refreshes #{config_name} while keeping its persisted value encrypted" do
        config = create(:installation_config, name: config_name, value: 'original-token')
        expect(GlobalConfig.get_value(config_name)).to eq('original-token')

        config.update!(value: 'updated-token')

        expect(config.reload.serialized_value['value']).to start_with(Payphone::TokenCipher::PREFIX)
        expect(config.serialized_value['value']).not_to include('updated-token')
        expect(config.value).to eq('updated-token')
        expect(GlobalConfig.get_value(config_name)).to eq('updated-token')
        expect(GlobalConfigService.load(config_name, nil)).to eq('updated-token')
      end
    end
  end

  describe 'Payphone token encryption' do
    it 'encrypts the token in installation_configs and decrypts it for the server' do
      installation_config.name = 'PAYPHONE_TOKEN'
      installation_config.value = 'payphone-secret-token'
      installation_config.save!

      expect(installation_config.reload.serialized_value['value']).not_to include('payphone-secret-token')
      expect(installation_config.value).to eq('payphone-secret-token')
      expect(installation_config.as_json.to_json).not_to include('payphone-secret-token')

      parameter_filter = ActiveSupport::ParameterFilter.new(Rails.application.config.filter_parameters)
      filtered = parameter_filter.filter('PAYPHONE_TOKEN' => 'payphone-secret-token')
      expect(filtered['PAYPHONE_TOKEN']).to eq('[FILTERED]')
    end
  end
end
