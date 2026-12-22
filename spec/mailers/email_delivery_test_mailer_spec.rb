require 'rails_helper'
require Rails.root.join 'spec/mailers/administrator_notifications/shared/smtp_config_shared.rb'

RSpec.describe EmailDeliveryTestMailer do
  include_context 'with smtp config'

  let(:mail) { described_class.delivery_test('agent@example.com', 'Jane Agent').message }
  let!(:brand_configuration) { create(:installation_config, name: 'BRAND_NAME', value: 'ChatHub') }

  it 'sends a branded test email to the user' do
    expect(mail.to).to eq(['agent@example.com'])
    expect(mail.from).to eq([Mail::Address.new(ApplicationMailer.default[:from]).address])
    expect(mail.subject).to eq('Email delivery check from ChatHub')
    expect(mail.body.encoded).to include('Your email arrived')
    expect(mail.body.encoded).to include('Support sent this message to check email delivery. No action is needed.')
  end

  it 'uses the installation brand name' do
    brand_configuration.update!(value: 'Acme')

    expect(mail.subject).to eq('Email delivery check from Acme')
    expect(mail.body.encoded).to include('Acme')
  end

  it 'sends to the supplied address when the name is blank' do
    message = described_class.delivery_test('agent@example.com', '').message

    expect(message.to).to eq(['agent@example.com'])
    expect(message.body.encoded).to include('Your email arrived')
  end

  it 'does not send when SMTP is not configured' do
    with_modified_env('SMTP_ADDRESS' => nil) do
      expect(mail).to be_a(ActionMailer::Base::NullMail)
    end
  end
end
