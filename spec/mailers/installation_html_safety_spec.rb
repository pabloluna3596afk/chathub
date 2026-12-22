require 'rails_helper'
require Rails.root.join 'spec/mailers/administrator_notifications/shared/smtp_config_shared.rb'

RSpec.describe 'Installation email HTML safety', type: :mailer do
  include_context 'with smtp config'

  let(:names) do
    {
      account: '<script>account()</script>', agent: '<script>agent()</script>',
      contact: '<script>contact()</script>', sender: '<script>sender()</script>',
      inbox: '<script>inbox()</script>', policy: '<script>policy()</script>', user: '<script>user()</script>'
    }
  end
  let(:account) { create(:account, name: names[:account]) }
  let!(:agent) { create(:user, :administrator, account: account, name: names[:agent], display_name: names[:agent]) }
  let(:contact) { create(:contact, account: account, name: names[:contact]) }
  let(:inbox) { create(:inbox, account: account, name: names[:inbox]) }
  let(:conversation) { create(:conversation, account: account, inbox: inbox, contact: contact, assignee: agent) }
  let(:sender) { create(:user, account: account, name: names[:sender], display_name: names[:sender]) }
  let(:message) { create(:message, account: account, conversation: conversation, sender: sender, content: 'Team reply') }
  let(:html) { mail.html_part&.body&.decoded || mail.body.decoded }

  shared_examples 'safe names in the rendered HTML' do |rendered_names|
    it 'escapes displayed names and never creates executable script elements' do
      document = Nokogiri::HTML(html)

      expect(document.at_css('h1')&.text).to be_present
      expect(document.css('script')).to be_empty
      names.each_value { |name| expect(html).not_to include(name) }
      rendered_names.each { |name| expect(html).to include(CGI.escapeHTML(names.fetch(name))) }
    end
  end

  {
    conversation_creation: false, conversation_assignment: false, conversation_mention: true,
    assigned_conversation_new_message: true, participating_conversation_new_message: true
  }.each do |action, with_message|
    context "with #{action}" do
      let(:mail) do
        AgentNotifications::ConversationNotificationsMailer.with(account: account)
                                                           .public_send(action, conversation, agent, with_message ? message : nil).message
      end

      before do
        message
        create(:message, account: account, conversation: conversation, sender: contact, content: 'Customer question')
      end

      it_behaves_like 'safe names in the rendered HTML', [:contact, :sender]
    end
  end

  [:sla_missed_first_response, :sla_missed_next_response, :sla_missed_resolution].each do |action|
    context "with #{action}" do
      let(:policy) { create(:sla_policy, account: account, name: names[:policy]) }
      let(:mail) do
        AgentNotifications::ConversationNotificationsMailer.with(account: account).public_send(action, conversation, agent, policy).message
      end

      it_behaves_like 'safe names in the rendered HTML', [:policy]
    end
  end

  {
    confirmation_instructions: true, reset_password_instructions: true, unlock_instructions: true,
    password_change: false, email_changed: false
  }.each do |action, with_token|
    context "with Devise #{action}" do
      let(:user) { create(:user, account: account, name: names[:user]) }
      let(:mail) do
        arguments = with_token ? [user, 'test-token', {}] : [user, {}]
        Devise::Mailer.with(account: account).public_send(action, *arguments).message
      end

      before do
        next unless action == :unlock_instructions

        # User does not enable Lockable; provide its URL helper only for this template rendering spec.
        mailer_instance = Devise::Mailer.new
        allow(Devise::Mailer).to receive(:new).and_return(mailer_instance)
        allow(mailer_instance).to receive(:view_context).and_wrap_original do |original, *arguments|
          context = original.call(*arguments)
          context.define_singleton_method(:unlock_url) { |_resource, **| 'https://app.example.com/unlock' }
          context
        end
      end

      it_behaves_like 'safe names in the rendered HTML', [:user]
    end
  end

  [false, true].each do |saml|
    context "with a #{saml ? 'SAML' : 'password'} invitation" do
      let(:user) { create(:user, account: account, inviter: agent, name: names[:user]) }
      let(:mail) { Devise::Mailer.with(account: account).confirmation_instructions(user, 'test-token', {}).message }

      before do
        create(:account_saml_settings, account: account) if saml
        user.update!(confirmed_at: nil)
      end

      it_behaves_like 'safe names in the rendered HTML', [:user, :agent, :account]
    end
  end

  [:facebook_disconnect, :instagram_disconnect, :tiktok_disconnect, :whatsapp_disconnect, :email_disconnect].each do |action|
    context "with #{action}" do
      let(:mail) { AdministratorNotifications::ChannelNotificationsMailer.with(account: account).public_send(action, inbox).message }

      it_behaves_like 'safe names in the rendered HTML', []
    end
  end

  [:verification_code, :new_device].each do |action|
    context "with device #{action}" do
      let(:mail) do
        metadata = { browser_name: names[:sender], platform_name: names[:policy], ip: '127.0.0.1' }
        arguments = action == :verification_code ? [agent, DeviceVerification.encrypt_code('123456'), metadata] : [agent, metadata]
        Enterprise::DeviceVerificationMailer.with(account: account).public_send(action, *arguments).message
      end

      it_behaves_like 'safe names in the rendered HTML', [:sender, :policy]
    end
  end

  context 'with an email delivery check' do
    let(:mail) { EmailDeliveryTestMailer.with(account: account).delivery_test(agent.email, names[:user]).message }

    it_behaves_like 'safe names in the rendered HTML', []
  end
end
