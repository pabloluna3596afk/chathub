require 'rails_helper'

# rails helper is using infer filetype to detect rspec type
# so we need to include type: :mailer to make this test work in enterprise namespace
RSpec.describe AgentNotifications::ConversationNotificationsMailer, type: :mailer do
  let(:class_instance) { described_class.new }
  let!(:account) { create(:account) }
  let(:agent) { create(:user, email: 'agent1@example.com', account: account) }
  let(:conversation) { create(:conversation, assignee: agent, account: account) }
  let(:names) do
    { agent: '<script>agent()</script>', inbox: '<script>inbox()</script>', policy: '<script>policy()</script>' }
  end

  shared_examples 'escaped SLA names' do
    it 'escapes the policy and keeps omitted names out of the subject, preview and HTML' do
      body = mail.body.decoded
      document = Nokogiri::HTML(body)
      preview = document.at_css('body').text

      expect(document.css('script')).to be_empty
      expect(body).to include(CGI.escapeHTML(names[:policy]))
      names.each_value { |name| expect(body).not_to include(name) }
      [:agent, :inbox].each do |name|
        [mail.subject, preview, body].each { |surface| expect(surface).not_to include(names.fetch(name)) }
      end
    end
  end

  before do
    create(:inbox_member, inbox: conversation.inbox, user: agent)
    allow(described_class).to receive(:new).and_return(class_instance)
    allow(class_instance).to receive(:smtp_config_set_or_development?).and_return(true)
  end

  describe 'sla_missed_first_response' do
    let(:sla_policy) { create(:sla_policy, account: account) }
    let(:mail) { described_class.with(account: account).sla_missed_first_response(conversation, agent, sla_policy).deliver_now }

    it 'renders the subject' do
      expect(mail.subject).to eq("First response overdue: ##{conversation.display_id}")
    end

    it 'renders the receiver email' do
      expect(mail.to).to eq([agent.email])
    end

    context 'when names contain HTML' do
      before do
        agent.update!(display_name: names[:agent])
        conversation.inbox.update!(name: names[:inbox])
        sla_policy.update!(name: names[:policy])
      end

      it_behaves_like 'escaped SLA names'
    end
  end

  describe 'sla_missed_next_response' do
    let(:sla_policy) { create(:sla_policy, account: account) }
    let(:mail) { described_class.with(account: account).sla_missed_next_response(conversation, agent, sla_policy).deliver_now }

    it 'renders the subject' do
      expect(mail.subject).to eq("Next response overdue: ##{conversation.display_id}")
    end

    it 'renders the receiver email' do
      expect(mail.to).to eq([agent.email])
    end

    context 'when names contain HTML' do
      before do
        agent.update!(display_name: names[:agent])
        conversation.inbox.update!(name: names[:inbox])
        sla_policy.update!(name: names[:policy])
      end

      it_behaves_like 'escaped SLA names'
    end
  end

  describe 'sla_missed_resolution' do
    let(:sla_policy) { create(:sla_policy, account: account) }
    let(:mail) { described_class.with(account: account).sla_missed_resolution(conversation, agent, sla_policy).deliver_now }

    it 'renders the subject' do
      expect(mail.subject).to eq("Resolution overdue: ##{conversation.display_id}")
    end

    it 'renders the receiver email' do
      expect(mail.to).to eq([agent.email])
    end

    context 'when names contain HTML' do
      before do
        agent.update!(display_name: names[:agent])
        conversation.inbox.update!(name: names[:inbox])
        sla_policy.update!(name: names[:policy])
      end

      it_behaves_like 'escaped SLA names'
    end
  end
end
