require 'rails_helper'

RSpec.describe Variables::DeliveryRenderer do
  let(:account) { build(:account, locale: 'en') }
  let(:contact) { build(:contact, account: account, name: name, email: nil) }
  let(:name) { '👩🏽‍⚕️' }
  let(:drops) { { 'contact' => ContactDrop.new(contact) } }

  ['.', '...', '🌸', '👩🏽‍⚕️', "\u3164", "\u200b", '-'].each do |invalid_name|
    context "with #{invalid_name.inspect}" do
      let(:name) { invalid_name }

      it 'renders a greeting without a name while preserving the stored value' do
        expect(described_class.new(drops: drops).render('Hola {{ contact.name }}, te ayudamos.')).to eq('Hola, te ayudamos.')
        expect(contact.name).to eq(invalid_name)
      end

      it 'uses a nonempty customer fallback in WhatsApp variables without changing the approved text' do
        source = { 'body' => { '1' => '{{ contact.name }}' } }
        rendered = described_class.new(drops: drops, whatsapp_template: true).render(source)
        expect(rendered.dig('body', '1')).to eq('customer')
        expect(source.dig('body', '1')).to eq('{{ contact.name }}')
      end
    end
  end

  [nil, '', "\u00a0"].product(
    [false, true], ['{{ contact.name }}', 'Hola {{ contact.first_name }}', '{% assign person = contact.name %}Hola {{ person }}']
  ).each do |missing_name, whatsapp_template, source|
    it "still reports #{missing_name.inspect} as missing in #{source} (template: #{whatsapp_template})" do
      contact.name = missing_name
      expect { described_class.new(drops: drops, whatsapp_template: whatsapp_template).render(source) }.to raise_error do |error|
        expect(error.class.name).to eq('Variables::DeliveryRenderer::Error')
        expect(error.status).to eq('missing')
      end
    end
  end

  it 'keeps explicit Liquid defaults and filters' do
    renderer = described_class.new(drops: drops)
    expect(renderer.render("Hola {{ contact.name | default: 'amiga' | upcase }},")).to eq('Hola AMIGA,')
    expect(renderer.render('Hola {{ contact.first_name | upcase }},')).to eq('Hola,')
    template_renderer = described_class.new(drops: drops, whatsapp_template: true)
    expect(template_renderer.render("{{ contact.name | default: 'amiga' | upcase }}")).to eq('AMIGA')
  end

  it 'still rejects other missing fields' do
    expect { described_class.new(drops: drops).render('Hola {{ contact.name }}, {{ contact.email }}') }.to raise_error do |error|
      expect(error.class.name).to eq('Variables::DeliveryRenderer::Error')
      expect(error.status).to eq('missing')
    end
  end

  it 'preserves raw code and leaves an empty entire message unsendable' do
    renderer = described_class.new(drops: drops)
    expect(renderer.render('Usa `{{ contact.name }}`.', protect_code: true)).to eq('Usa `{{ contact.name }}`.')
    expect { renderer.render('{{ contact.name }}') }.to raise_error do |error|
      expect(error.class.name).to eq('Variables::DeliveryRenderer::Error')
    end
  end

  it 'supports the conversation name alias' do
    conversation = instance_double(Conversation, contact: contact)
    context = drops.merge('conversation' => ConversationDrop.new(conversation))
    expect(described_class.new(drops: context).render('Hola {{ conversation.contact_name }},')).to eq('Hola,')
    expect(described_class.new(drops: context, whatsapp_template: true).render('{{ conversation.contact_name }}')).to eq('customer')
  end

  it 'omits a missing name through Liquid assign in free text' do
    renderer = described_class.new(drops: drops)
    expect(renderer.render('{% assign person = contact.name %}Hola {{ person }},')).to eq('Hola,')
    expect(renderer.render('{% assign person = contact.name %}{{ person | default: "amiga" }}')).to eq('amiga')
  end

  it 'omits the conversation alias through Liquid assign in free text' do
    context = drops.merge('conversation' => ConversationDrop.new(instance_double(Conversation, contact: contact)))
    expect(described_class.new(drops: context).render('{% assign person = conversation.contact_name %}Hola {{ person }},')).to eq('Hola,')
  end

  it 'keeps the WhatsApp fallback through Liquid assign' do
    renderer = described_class.new(drops: drops, whatsapp_template: true)
    expect(renderer.render('{% assign person = contact.name %}Hola {{ person }},')).to eq('Hola customer,')
  end

  it 'localizes the nonempty WhatsApp fallback in Spanish' do
    account.locale = 'es'
    expect(described_class.new(drops: drops, whatsapp_template: true).render('{{ contact.name }}')).to eq('cliente')
  end
end
