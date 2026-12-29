# frozen_string_literal: true

require 'rails_helper'

RSpec.describe AgentNotifications::ConversationNotificationsMailer do
  let(:class_instance) { described_class.new }
  let!(:account) { create(:account) }
  let(:agent) { create(:user, email: 'agent1@example.com', account: account) }
  let(:conversation) { create(:conversation, assignee: agent, account: account) }
  let(:names) do
    { agent: '<script>agent()</script>', contact: '<script>contact()</script>',
      sender: '<script>sender()</script>', inbox: '<script>inbox()</script>' }
  end

  shared_examples 'escaped notification names' do |visible_names, omitted_names|
    it 'escapes visible names and keeps omitted names out of the subject, preview and HTML' do
      body = mail.body.decoded
      document = Nokogiri::HTML(body)
      preview = document.at_css('body').text

      expect(document.css('script')).to be_empty
      names.each_value { |name| expect(body).not_to include(name) }
      visible_names.each { |name| expect(body).to include(CGI.escapeHTML(names.fetch(name))) }
      omitted_names.each do |name|
        [mail.subject, preview, body].each { |surface| expect(surface).not_to include(names.fetch(name)) }
      end
    end
  end

  before do
    create(:inbox_member, inbox: conversation.inbox, user: agent)
    allow(described_class).to receive(:new).and_return(class_instance)
    allow(class_instance).to receive(:smtp_config_set_or_development?).and_return(true)
  end

  describe 'conversation_creation' do
    let(:mail) { described_class.with(account: account).conversation_creation(conversation, agent, nil).deliver_now }

    it 'renders the subject' do
      expect(mail.subject).to eq("New conversation ##{conversation.display_id} in #{conversation.inbox.sanitized_name}")
    end

    it 'renders the receiver email' do
      expect(mail.to).to eq([agent.email])
    end

    it 'renders the manage notification preferences footer link' do
      expect(mail.body.encoded).to match('Notification preferences')
      expect(mail.body.encoded).to include("/app/accounts/#{account.id}/profile/settings")
    end

    context 'when names contain HTML' do
      before do
        agent.update!(display_name: names[:agent])
        conversation.inbox.update!(name: names[:inbox])
        conversation.contact.update!(name: names[:contact])
        create(:message, conversation: conversation, account: account, sender: conversation.contact)
      end

      it_behaves_like 'escaped notification names', [:contact], [:agent, :inbox]
    end

    context 'when a message contains escaped Markdown' do
      before do
        create(:message, conversation: conversation, account: account,
                         content: "See \\[the docs\\]\\(https://example.com/docs\\) \\!\\[\\]\\(https://example.com/p.png\\)\n\nSecond paragraph")
      end

      it 'renders the message as text' do
        body = mail.body.decoded

        expect(body).not_to include('<a href="https://example.com/docs"')
        expect(body).not_to include('<img')
        expect(body).to include('<p>See [the docs](https://example.com/docs) ![](https://example.com/p.png)</p>')
        expect(body).to include('<p>Second paragraph</p>')
      end
    end
  end

  describe 'conversation_assignment' do
    let(:mail) { described_class.with(account: account).conversation_assignment(conversation, agent, nil).deliver_now }

    it 'renders the subject' do
      expect(mail.subject).to eq("Conversation ##{conversation.display_id} assigned to you")
    end

    it 'renders the receiver email' do
      expect(mail.to).to eq([agent.email])
    end

    context 'when names contain HTML' do
      before do
        agent.update!(display_name: names[:agent])
        conversation.contact.update!(name: names[:contact])
        create(:message, conversation: conversation, account: account, sender: conversation.contact)
      end

      it_behaves_like 'escaped notification names', [:contact], [:agent]
    end
  end

  describe 'conversation_mention' do
    let(:contact) { create(:contact, name: nil, account: account) }
    let(:another_agent) { create(:user, email: 'agent2@example.com', account: account) }
    let(:message) { create(:message, conversation: conversation, account: account, sender: another_agent) }
    let(:mail) { described_class.with(account: account).conversation_mention(conversation, agent, message).deliver_now }
    let(:contact_inbox) { create(:contact_inbox, account: account, inbox: conversation.inbox) }

    before do
      create(:message, conversation: conversation, account: account, sender: contact)
      create(:message, conversation: conversation, account: account, sender: contact)
      create(:message, conversation: conversation, account: account, sender: contact)
    end

    it 'renders the subject' do
      expect(mail.subject).to eq("You were mentioned in conversation ##{conversation.display_id}")
    end

    it 'renders the receiver email' do
      expect(mail.to).to eq([agent.email])
    end

    it 'renders the senders name' do
      expect(mail.body.decoded).to include(CGI.escapeHTML(another_agent.display_name))
    end

    context 'when names contain HTML' do
      before do
        agent.update!(display_name: names[:agent])
        another_agent.update!(display_name: names[:sender])
        conversation.contact.update!(name: names[:contact])
        create(:message, conversation: conversation, account: account, sender: conversation.contact)
      end

      it_behaves_like 'escaped notification names', [:sender, :contact], [:agent]
    end

    it 'renders escaped Markdown in the mentioning message as text' do
      message.update!(content: '\\[the docs\\]\\(https://example.com/docs\\)')

      body = mail.body.decoded

      expect(body).not_to include('<a href="https://example.com/docs"')
      expect(body).to include('<p>[the docs](https://example.com/docs)</p>')
    end

    it 'renders Customer if contacts name not available in the conversation' do
      expect(contact.name).to be_nil
      expect(conversation.recent_messages).not_to be_empty
      expect(mail.body.encoded).to match('Incoming Message')
    end
  end

  describe 'assigned_conversation_new_message' do
    let(:message) { create(:message, conversation: conversation, account: account) }
    let(:mail) { described_class.with(account: account).assigned_conversation_new_message(conversation, agent, message).deliver_now }

    it 'renders the subject' do
      expect(mail.subject).to eq("New message in conversation ##{message.conversation.display_id}")
    end

    it 'renders the receiver email' do
      expect(mail.to).to eq([agent.email])
    end

    it 'will not send email if agent is online' do
      OnlineStatusTracker.update_presence(conversation.account.id, 'User', agent.id)
      expect(mail).to be_nil
    end

    context 'when names contain HTML' do
      before do
        agent.update!(display_name: names[:agent])
        conversation.contact.update!(name: names[:contact])
        message.update!(sender: conversation.contact)
      end

      it_behaves_like 'escaped notification names', [:contact], [:agent]
    end
  end

  describe 'participating_conversation_new_message' do
    let(:message) { create(:message, conversation: conversation, account: account) }
    let(:mail) { described_class.with(account: account).participating_conversation_new_message(conversation, agent, message).deliver_now }

    it 'renders the subject' do
      expect(mail.subject).to eq("New message in conversation ##{message.conversation.display_id}")
    end

    it 'renders the receiver email' do
      expect(mail.to).to eq([agent.email])
    end

    it 'will not send email if agent is online' do
      OnlineStatusTracker.update_presence(conversation.account.id, 'User', agent.id)
      expect(mail).to be_nil
    end

    context 'when names contain HTML' do
      before do
        agent.update!(display_name: names[:agent])
        conversation.contact.update!(name: names[:contact])
        message.update!(sender: conversation.contact)
      end

      it_behaves_like 'escaped notification names', [:contact], [:agent]
    end
  end
end
