require 'rails_helper'

RSpec.describe Contacts::NamePresenter do
  ['.', '...', '🌸', '👩🏽‍⚕️', "\u3164", "\u200b", '-'].each do |name|
    context "with #{name.inspect}" do
      let(:contact) { build(:contact, name: name, phone_number: '+593987001122', email: nil, additional_attributes: {}) }

      it 'formats the phone without modifying the saved name' do
        expect(described_class.display(contact, fallback_label: 'Contacto #8')).to eq('+593 98 700 1122')
        expect(contact.name).to eq(name)
        expect(described_class.customer_name(name)).to eq('')
      end

      it 'uses the localized ID label without a phone or email' do
        contact.phone_number = nil
        expect(described_class.display(contact, fallback_label: 'Contacto #8')).to eq('Contacto #8')
      end

      it 'does not use restricted phone numbers or emails' do
        contact.email = 'ana@example.test'
        expect(described_class.display(contact, fallback_label: 'Contacto #8', phone_visible: false)).to eq('ana@example.test')
        expect(described_class.display(contact, fallback_label: 'Contacto #8', phone_visible: false, email_visible: false)).to eq('Contacto #8')
      end
    end
  end

  ['Ana 🌸', '李', 'محمد', '7'].each do |name|
    it "preserves meaningful name #{name}" do
      contact = build(:contact, name: name, phone_number: nil, email: nil)
      expect(described_class.display(contact, fallback_label: 'Contacto #8')).to eq(name)
      contact.phone_number = '+593987001122'
      expect(described_class.display(contact, fallback_label: 'Contacto #8')).to eq(name)
      expect(described_class.customer_name(name)).to eq(name)
    end
  end

  it 'uses email before the social username' do
    contact = build(:contact, name: '.', phone_number: nil, email: 'ana@example.test', additional_attributes: { social_telegram_user_name: '@ana' })
    expect(described_class.display(contact, fallback_label: 'Contacto #8')).to eq('ana@example.test')
    contact.email = nil
    expect(described_class.display(contact, fallback_label: 'Contacto #8')).to eq('@ana')
  end

  it 'does not recover restricted values from social profile aliases' do
    contact = build(:contact, name: '.', phone_number: nil, email: nil, additional_attributes: {
                      social_whatsapp_user_name: '+593987001122', social_profiles: { telegram: 'ana@example.test' }
                    })
    expect(described_class.display(contact, fallback_label: 'Contacto #8', phone_visible: false, email_visible: false)).to eq('Contacto #8')
  end

  ['+593987001122', '593 98 700 1122', 'ANA@example.test'].each do |name|
    it "does not expose a restricted field saved as name #{name}" do
      contact = build(:contact, name: name, phone_number: '+593987001122', email: 'ana@example.test', additional_attributes: {})
      expect(described_class.display(contact, fallback_label: 'Contacto #8', phone_visible: false, email_visible: false)).to eq('Contacto #8')
    end
  end

  it 'keeps a short stored phone visible when it cannot be formatted' do
    contact = build(:contact, name: '.', phone_number: '+1')
    expect(described_class.display(contact, fallback_label: 'Contacto #8')).to eq('+1')
  end
end
