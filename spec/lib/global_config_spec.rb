require 'rails_helper'

describe GlobalConfig do
  subject(:trigger) { described_class }

  describe '.invalidate_cache' do
    it 'invalidates the requested keys and preserves unrelated cache entries' do
      create(:installation_config, name: 'CACHE_FIRST', value: 'first')
      create(:installation_config, name: 'CACHE_SECOND', value: false)
      create(:installation_config, name: 'CACHE_UNCHANGED', value: { 'limit' => 5 })
      described_class.get('CACHE_FIRST', 'CACHE_SECOND', 'CACHE_UNCHANGED')

      described_class.invalidate_cache('CACHE_FIRST', 'CACHE_SECOND')

      expect(InstallationConfig).to receive(:find_by).with(name: 'CACHE_FIRST').and_call_original
      expect(InstallationConfig).to receive(:find_by).with(name: 'CACHE_SECOND').and_call_original
      expect(InstallationConfig).not_to receive(:find_by).with(name: 'CACHE_UNCHANGED')
      expect(described_class.get_value('CACHE_FIRST')).to eq('first')
      expect(described_class.get_value('CACHE_SECOND')).to be false
      expect(described_class.get_value('CACHE_UNCHANGED')).to eq('limit' => 5)
    end
  end

  describe 'execute' do
    context 'when called with default options' do
      before do
        described_class.clear_cache
      end

      it 'hit DB for the first call' do
        expect(InstallationConfig).to receive(:find_by)
        described_class.get('test')
      end

      it 'get from cache for subsequent calls' do
        # this loads from DB
        described_class.get('test')

        # subsequent calls should not hit DB
        expect(InstallationConfig).not_to receive(:find_by)
        described_class.get('test')
      end

      it 'clears cache and fetch from DB next time, when clear_cache is called' do
        # this loads from DB and is cached
        described_class.get('test')

        # clears the cache
        described_class.clear_cache

        # should be loaded from DB
        expect(InstallationConfig).to receive(:find_by).with({ name: 'test' }).and_return(nil)
        described_class.get('test')
      end
    end
  end
end
