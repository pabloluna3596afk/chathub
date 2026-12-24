require 'rails_helper'

RSpec.describe Whatsapp::TemplateContentRendererService do
  let(:contact) { build(:contact, account: build(:account, locale: 'en'), name: '🌸') }
  let(:drops) { Variables::ContextFactory.for_whatsapp_template('contact' => ContactDrop.new(contact)) }

  ['Hola {{ contact.name }},', '{% assign person = contact.name %}Hola {{ person }},'].each do |content|
    it "keeps a nonempty approved-template fallback in #{content}" do
      renderer = described_class.new(content: content, body_params: {}, value_renderer: ->(value) { value }, message_drops: drops)
      expect(renderer.perform).to eq('Hola customer,')
      expect(contact.name).to eq('🌸')
    end
  end

  it 'preserves numbered parameters and an explicit Liquid default' do
    renderer = described_class.new(content: 'Hola {{ contact.name | default: "amiga" }}, {{1}}', body_params: { '1' => 'documento' },
                                   value_renderer: ->(value) { value }, message_drops: drops)
    expect(renderer.perform).to eq('Hola amiga, documento')
  end
end
