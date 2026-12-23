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

  context 'with a daily Captain template cap notification without .with' do
    it 'delivers to administrators through the real mailer' do
      previous_method = ActionMailer::Base.delivery_method
      ActionMailer::Base.delivery_method = :test
      expect do
        AdministratorNotifications::AccountNotificationMailer.captain_template_cap_reached(account, 50).deliver_now
      end.to change { ActionMailer::Base.deliveries.size }.by(1)
      expect(ActionMailer::Base.deliveries.last.to).to include(agent.email)
    ensure
      ActionMailer::Base.delivery_method = previous_method
    end
  end

  context 'with hostile conversation content' do
    let(:payload) { "<script>alert('mail')</script><img src=x onerror=alert(1)>\nFirst line\n\nSecond line\n\n[Read more](https://example.com/help)" }

    [:conversation_creation, :conversation_assignment, :conversation_mention,
     :assigned_conversation_new_message, :participating_conversation_new_message].each do |action|
      it "safely renders message content in #{action}" do
        message.update!(content: payload)
        email = AgentNotifications::ConversationNotificationsMailer.with(account: account).public_send(action, conversation, agent, message).message
        document = Nokogiri::HTML(email.body.decoded)
        expect(document.css('script, img[onerror], [onclick]')).to be_empty
        expect(document.text).to include('First line', 'Second line', 'Read more')
        expect(document.css('p').map(&:text)).to include('Second line', 'Read more')
      end
    end
  end

  context 'with hostile automation content' do
    let(:payload) { "<script>alert('mail')</script><img src=x onerror=alert(1)>\nFirst line\nSecond line\n<a href=\"https://example.com/help\">Read more</a><a href=\"javascript:alert(1)\">Bad link</a>" }

    [:conversation_creation, :conversation_updated, :message_created].each do |template|
      it "sanitizes #{template} while retaining line breaks and safe links" do
        source = Rails.root.join("app/views/mailers/team_notifications/automation_notification_mailer/#{template}.liquid").read
        rendered = Liquid::Template.parse(source).render!({ 'custom_message' => payload }, filters: [InstallationMailerHelper])
        document = Nokogiri::HTML(rendered)
        expect(document.css('script, img[onerror], [onclick], a[href^="javascript:"]')).to be_empty
        expect(document.text).to include('First line', 'Second line')
        expect(document.css('br')).not_to be_empty
        expect(document.at_css('a[href="https://example.com/help"]')&.text).to eq('Read more')
      end
    end

    it 'sanitizes the content in the fully rendered automation email' do
      team = create(:team, account: account)
      create(:team_member, team: team, user: agent)
      email = TeamNotifications::AutomationNotificationMailer.with(account: account).conversation_creation(conversation, team, payload).message
      document = Nokogiri::HTML(email.body.decoded)
      expect(document.css('script, img[onerror], a[href^="javascript:"]')).to be_empty
      expect(document.at_css('a[href="https://example.com/help"]')).to be_present
      expect(document.css('br')).not_to be_empty
    end
  end

  it 'cannot inject mail headers through a multiline plan name in the subject' do
    agent.update!(email: 'safe-agent@example.com')
    plan = Plan.create!(name: "Plan\r\nBcc: injected@example.com\nX-Injected: yes", slug: 'header-safety')
    payment = PayphonePayment.create!(
      account: account, user: agent, plan: plan,
      client_transaction_id: SecureRandom.uuid, amount: 100, amount_without_tax: 100,
      amount_with_tax: 0, tax: 0, base_cents: 100, tax_cents: 0, commission_cents: 0
    )
    payment.transition_to!('approved', attributes: { paid_at: Time.current, period_start: Time.current, period_end: 30.days.from_now })
    decoded = Timeout.timeout(5) do
      email = PayphoneReceiptMailer.with(account: account, payment: payment).receipt.message
      Mail.read_from_string(email.encoded)
    end
    expect(decoded.bcc).to be_nil
    expect(decoded['X-Injected']).to be_nil
    expect(Array(decoded.to)).to eq([agent.email])
    expect(decoded.subject).to include('Plan', 'Bcc: injected@example.com')
    expect(decoded.subject).not_to match(/[\r\n]/)
  end
end
