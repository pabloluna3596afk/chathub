require 'rails_helper'
require Rails.root.join 'spec/mailers/administrator_notifications/shared/smtp_config_shared.rb'

RSpec.describe 'Installation mailer recipient locales', type: :mailer do
  include_context 'with smtp config'

  let(:account) { create(:account, locale: 'en') }
  let(:user) { create(:user, account: account, ui_settings: {}) }
  let(:html_body) { mail.html_part&.body&.decoded || mail.body.decoded }

  shared_examples 'recipient language preference' do |english_heading, spanish_heading|
    it 'uses Spanish for a Spanish-speaking user in an English account' do
      user.update!(ui_settings: { 'locale' => 'es' })

      expect(html_body).to include('lang="es"', spanish_heading)
      expect(I18n.locale).to eq(:en)
    end

    it 'uses English for an English-speaking user in a Spanish account' do
      account.update!(locale: 'es')
      user.update!(ui_settings: { 'locale' => 'en' })

      expect(html_body).to include('lang="en"', english_heading)
      expect(I18n.locale).to eq(:en)
    end

    it 'uses the account language when the user has no language preference' do
      account.update!(locale: 'es')

      expect(html_body).to include('lang="es"', spanish_heading)
      expect(I18n.locale).to eq(:en)
    end
  end

  context 'with an agent notification' do
    let(:conversation) { create(:conversation, account: account, assignee: user) }
    let(:mail) do
      AgentNotifications::ConversationNotificationsMailer.with(account: account)
                                                         .conversation_assignment(conversation, user, nil).message
    end

    it_behaves_like 'recipient language preference', 'Conversation assigned', 'Conversación asignada'
  end

  context 'with a Devise notification' do
    let(:mail) { Devise::Mailer.with(account: account).confirmation_instructions(user, 'confirmation-token', {}).message }

    it_behaves_like 'recipient language preference', 'Your account is ready', 'Tu cuenta está lista'
  end

  context 'with a device verification email' do
    let(:mail) do
      Enterprise::DeviceVerificationMailer.with(account: account)
                                          .verification_code(user, DeviceVerification.encrypt_code('123456'), {}).message
    end

    it_behaves_like 'recipient language preference', 'Verify your sign-in', 'Verifica tu inicio de sesión'
  end

  context 'with an email delivery check' do
    let(:mail) { EmailDeliveryTestMailer.with(account: account, user: user).delivery_test(user.email, user.name).message }

    it_behaves_like 'recipient language preference', 'Your email arrived', 'El correo llegó correctamente'
  end
end
