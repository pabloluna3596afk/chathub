require 'rails_helper'

RSpec.describe Whatsapp::CampaignConversationAttributor do
  let(:account) { create(:account) }
  let(:channel) do
    create(:channel_whatsapp, provider: 'whatsapp_cloud', account: account, sync_templates: false, validate_provider_config: false)
  end
  let(:inbox) { channel.inbox }
  let(:contact) { create(:contact, account: account, phone_number: '+16503071063') }
  let(:contact_inbox) { create(:contact_inbox, contact: contact, inbox: inbox, source_id: '16503071063') }
  let(:conversation) { create(:conversation, account: account, inbox: inbox, contact: contact, contact_inbox: contact_inbox) }
  let(:template_params) do
    {
      'name' => 'ticket_status_updated',
      'namespace' => '23423423_2342423_324234234_2343224',
      'category' => 'UTILITY',
      'language' => 'en',
      'processed_params' => { 'name' => 'John', 'ticket_id' => '2332' }
    }
  end
  let(:campaign) do
    create(:campaign, account: account, inbox: inbox, campaign_type: :one_off, template_params: template_params)
  end
  let(:context_id) { 'wamid.ORIGINAL_MESSAGE_ID' }
  let(:message_payload) do
    {
      context: { from: '16503071063', id: context_id },
      from: '16503071063',
      id: 'wamid.REPLY_MESSAGE_ID',
      text: { body: 'Yes' },
      type: 'text'
    }.with_indifferent_access
  end
  let(:sent_at) { 2.hours.ago.change(usec: 0) }

  before { account.enable_features!(:whatsapp_campaign) }

  def create_recipient(for_campaign: campaign, for_inbox: inbox)
    CampaignRecipient.create!(
      account: account,
      campaign: for_campaign,
      contact: contact,
      inbox: for_inbox,
      status: :sent,
      source_id: context_id,
      sent_at: sent_at
    )
  end

  def perform_attribution(payload = message_payload)
    described_class.new(
      conversation: conversation,
      inbox: inbox,
      message_payload: payload,
      outgoing_echo: false
    ).perform
  end

  it 'sets campaign_id when context.id matches a campaign recipient' do
    create_recipient

    perform_attribution

    expect(conversation.reload.campaign_id).to eq(campaign.id)
  end

  it 'does not change campaign_id when context is missing' do
    create_recipient

    perform_attribution(message_payload.except(:context))

    expect(conversation.reload.campaign_id).to be_nil
    expect(conversation.messages.count).to eq(0)
  end

  it 'keeps the origin campaign and records the newly answered campaign in the history' do
    other_campaign = create(:campaign, account: account, inbox: inbox, campaign_type: :one_off, title: 'Other')
    conversation.update!(campaign_id: other_campaign.id)
    create_recipient

    perform_attribution

    expect(conversation.reload.campaign_id).to eq(other_campaign.id)
    expect(conversation.messages.find_by!(source_id: context_id).additional_attributes['campaign_id']).to eq(campaign.id)
  end

  it 'does not attribute a quoted delivery belonging to another contact' do
    recipient = create_recipient
    recipient.update!(contact: create(:contact, account: account))

    perform_attribution

    expect(conversation.reload.campaign_id).to be_nil
    expect(conversation.messages).to be_empty
  end

  it 'uses the resolved contact identity regardless of phone formatting' do
    create_recipient
    contact.update!(phone_number: '+593999111222')

    perform_attribution(message_payload.merge(from: '593999111222'))

    expect(conversation.reload.campaign_id).to eq(campaign.id)
  end

  it 'does not attribute outgoing echoes' do
    create_recipient

    described_class.new(conversation: conversation, inbox: inbox, message_payload: message_payload, outgoing_echo: true).perform

    expect(conversation.reload.campaign_id).to be_nil
    expect(conversation.messages).to be_empty
  end

  it 'does not attribute when the feature is disabled' do
    account.disable_features!(:whatsapp_campaign)
    create_recipient

    perform_attribution

    expect(conversation.reload.campaign_id).to be_nil
    expect(conversation.messages).to be_empty
  end

  it 'records only the explicitly quoted campaign when several campaigns were sent' do
    create_recipient
    other_campaign = create(:campaign, account: account, inbox: inbox, campaign_type: :one_off)
    create(:campaign_recipient, campaign: other_campaign, account: account, inbox: inbox, contact: contact,
                                source_id: 'wamid.LATER_CAMPAIGN', status: :sent, sent_at: 1.hour.ago)

    perform_attribution

    expect(conversation.reload.campaign_id).to eq(campaign.id)
    expect(conversation.messages.pluck(:source_id)).to eq([context_id])
  end

  it 'records campaign context on a reopened conversation' do
    create_recipient
    conversation.resolved!
    conversation.open!

    perform_attribution

    expect(conversation.reload.campaign_id).to eq(campaign.id)
    expect(conversation.messages.count).to eq(1)
  end

  it 'does not attribute from a recipient in another inbox' do
    other_channel = create(:channel_whatsapp, provider: 'whatsapp_cloud', account: account,
                                              sync_templates: false, validate_provider_config: false)
    other_campaign = create(:campaign, account: account, inbox: other_channel.inbox, campaign_type: :one_off,
                                       template_params: template_params)
    create_recipient(for_campaign: other_campaign, for_inbox: other_channel.inbox)

    perform_attribution

    expect(conversation.reload.campaign_id).to be_nil
  end

  describe 'possible replies without a Meta reference' do
    let!(:recipient) { create_recipient }
    let!(:reply) do
      create(:message, conversation: conversation, account: account, inbox: inbox, sender: contact,
                       message_type: :incoming, source_id: message_payload[:id], content: 'What is the price?')
    end
    let(:free_text) { message_payload.except(:context) }

    it 'keeps only a presentation reference, without changing attribution, metrics, filters or automation data' do
      stats = campaign.reload.execution_stats.deep_dup
      recipients = campaign.campaign_recipients.pluck(:status, :source_id)
      perform_attribution(free_text)

      expect(reply.reload.additional_attributes).to eq('possible_campaign_recipient_id' => recipient.id)
      expect(reply.content_attributes).to eq({})
      expect(conversation.reload.campaign_id).to be_nil
      expect(Conversation.where(campaign_id: campaign.id)).not_to include(conversation)
      expect(campaign.reload.execution_stats).to eq(stats)
      expect(campaign.campaign_recipients.pluck(:status, :source_id)).to eq(recipients)
      expect(conversation.messages.count).to eq(1)
    end

    it 'does not become campaign context for Captain, reports or campaign automations' do
      rule = create(:automation_rule, account: account, event_name: 'conversation_updated', conditions: [
                      { 'attribute_key' => 'campaign_id', 'filter_operator' => 'equal_to', 'values' => [campaign.id] }
                    ])
      analytics = Api::V1::Accounts::Campaigns::AnalyticsController.new
      analytics.instance_variable_set(:@campaign, campaign)
      metrics = analytics.send(:delivery_metrics)
      allow(AutomationRules::ActionService).to receive(:new)

      perform_attribution(free_text)
      event = Events::Base.new('conversation_updated', Time.current, conversation: conversation.reload)
      AutomationRuleListener.instance.conversation_updated(event)
      expect(AutomationRules::ActionService).not_to have_received(:new)
      expect(AutomationRules::ConditionsFilterService.new(rule, conversation, {}).perform).to be(false)
      expect(analytics.send(:delivery_metrics)).to eq(metrics)

      runner = Captain::Assistant::AgentRunnerService.allocate
      runner.instance_variable_set(:@conversation, conversation)
      state = {}
      runner.send(:build_conversation_state, state)
      expect(state).not_to have_key(:campaign)
    end

    it 'suggests nothing with two eligible sends' do
      another = create(:campaign, account: account, inbox: inbox, campaign_type: :one_off)
      create(:campaign_recipient, account: account, campaign: another, inbox: inbox, contact: contact,
                                  sent_at: 1.hour.ago, source_id: 'wamid.SECOND', status: :sent)
      perform_attribution(free_text)
      expect(reply.reload.additional_attributes).to eq({})
    end

    it 'suggests nothing after 24 hours' do
      recipient.update!(sent_at: 25.hours.ago)
      perform_attribution(free_text)
      expect(reply.reload.additional_attributes).to eq({})
    end

    it 'ignores other inboxes' do
      other = create(:channel_whatsapp, account: account, sync_templates: false, validate_provider_config: false).inbox
      recipient.update!(inbox: other)
      perform_attribution(free_text)
      expect(reply.reload.additional_attributes).to eq({})
    end

    it 'does not add a second possible reference in an existing thread' do
      create(:message, conversation: conversation, account: account, inbox: inbox, sender: contact,
                       message_type: :incoming, created_at: 1.hour.ago, content: 'Earlier response')
      perform_attribution(free_text)
      expect(reply.reload.additional_attributes).to eq({})
    end

    it 'does not consider an older open thread a reply to a later send' do
      create(:message, conversation: conversation, account: account, inbox: inbox, sender: contact,
                       message_type: :incoming, created_at: 3.hours.ago, content: 'Before the campaign')
      perform_attribution(free_text)
      expect(reply.reload.additional_attributes['possible_campaign_recipient_id']).to eq(recipient.id)
    end

    it 'does not downgrade an unknown explicit reference to possible' do
      perform_attribution(message_payload.merge(context: { id: 'wamid.UNKNOWN' }))
      expect(reply.reload.additional_attributes).to eq({})
    end

    it 'does not infer a response from an image or button without context' do
      perform_attribution(free_text.merge(type: 'image'))
      expect(reply.reload.additional_attributes).to eq({})
    end

    it 'still attributes a later confirmed reply' do
      perform_attribution(free_text)
      confirmed = create(:message, conversation: conversation, account: account, inbox: inbox, sender: contact,
                                   message_type: :incoming, source_id: 'wamid.CONFIRMED', content: 'Yes')
      perform_attribution(message_payload.merge(id: confirmed.source_id))
      expect(conversation.reload.campaign_id).to eq(campaign.id)
      expect(confirmed.reload.content_attributes['in_reply_to']).to be_present
    end

    it 'resolves possible template variables in a batch without queries per contact' do
      agent = create(:user, account: account)
      contact.update!(assigned_agent: agent)
      params = template_params.deep_dup
      params['processed_params'] = { 'name' => '{{contact.assigned_agent.name}}', 'ticket_id' => '{{contact.name}}' }
      campaign.update!(sender: agent, template_params: params)
      perform_attribution(free_text)
      other_contact = create(:contact, account: account, assigned_agent: agent)
      other_contact_inbox = create(:contact_inbox, inbox: inbox, contact: other_contact)
      other_conversation = create(:conversation, account: account, inbox: inbox, contact: other_contact, contact_inbox: other_contact_inbox)
      other_recipient = create(:campaign_recipient, account: account, campaign: campaign, inbox: inbox, contact: other_contact,
                                                    status: :sent, sent_at: sent_at, source_id: 'wamid.BATCH')
      other_reply = create(:message, account: account, conversation: other_conversation, inbox: inbox, sender: other_contact,
                                     message_type: :incoming, content: 'Interested',
                                     additional_attributes: { possible_campaign_recipient_id: other_recipient.id })
      messages = [reply.reload, other_reply.reload]
      one_queries = []
      many_queries = []
      ActiveSupport::Notifications.subscribed(->(*args) { one_queries << args.last[:sql] if args.last[:sql].start_with?('SELECT') },
                                              'sql.active_record') do
        Whatsapp::CampaignReplyPresenter.new(messages.first(1)).perform
      end
      ActiveSupport::Notifications.subscribed(->(*args) { many_queries << args.last[:sql] if args.last[:sql].start_with?('SELECT') },
                                              'sql.active_record') do
        Whatsapp::CampaignReplyPresenter.new(messages).perform
      end
      expect(messages.map(&:campaign_reply)).to all(include(kind: 'possible'))
      expect(many_queries.size).to eq(one_queries.size)
    end

    it 'builds dashboard-only possible context without a template message' do
      recipient.update!(message_content: 'Our December offers')
      perform_attribution(free_text)
      Whatsapp::CampaignReplyPresenter.new([reply.reload]).perform
      expect(reply.campaign_reply).to include(kind: 'possible', title: campaign.title, content: recipient.message_content)
      expect(reply.push_event_data).not_to have_key(:campaign_reply)
      expect(conversation.messages.count).to eq(1)
    end
  end

  describe 'the campaign message shown in the chat' do
    let!(:reply) do
      create(:message, conversation: conversation, account: account, inbox: inbox, message_type: :incoming,
                       source_id: 'wamid.REPLY_MESSAGE_ID', content: 'Yes',
                       content_attributes: { 'in_reply_to_external_id' => context_id })
    end

    before { create_recipient }

    it 'adds what the campaign sent, dated when it was sent and carrying the campaign' do
      perform_attribution

      message = conversation.messages.find_by(source_id: context_id)
      expect(message).to be_outgoing
      expect(message.additional_attributes['campaign_id']).to eq(campaign.id)
      expect(message.additional_attributes['template_params']['name']).to eq('ticket_status_updated')
      expect(message.created_at).to eq(sent_at)
    end

    it 'points the reply at the campaign message' do
      perform_attribution

      message = conversation.messages.find_by(source_id: context_id)
      expect(reply.reload.content_attributes['in_reply_to']).to eq(message.id)
    end

    %w[button interactive].each do |type|
      it "shows confirmed context for a #{type} reply with a Meta reference" do
        perform_attribution(message_payload.merge(type: type, text: nil))
        Whatsapp::CampaignReplyPresenter.new([reply.reload]).perform
        expect(reply.campaign_reply).to include(kind: 'confirmed', title: campaign.title)
        expect(conversation.reload.campaign_id).to eq(campaign.id)
      end
    end

    it 'keeps the conversation as recent as the reply' do
      activity = conversation.reload.last_activity_at

      perform_attribution

      expect(conversation.reload.last_activity_at).to eq(activity)
    end

    it 'does not add the message twice' do
      perform_attribution
      conversation.update!(campaign_id: nil)

      expect { perform_attribution }.not_to(change { conversation.messages.count })
    end

    it 'links a later reply to the existing campaign message without duplicating it' do
      perform_attribution
      later_reply = create(:message, conversation: conversation, account: account, inbox: inbox, message_type: :incoming,
                                     source_id: 'wamid.LATER_REPLY', content: 'Another question',
                                     content_attributes: { 'in_reply_to_external_id' => context_id })

      expect { perform_attribution(message_payload.merge(id: later_reply.source_id)) }.not_to(change { conversation.messages.count })

      expect(later_reply.reload.content_attributes['in_reply_to']).to eq(reply.reload.content_attributes['in_reply_to'])
    end

    it 'shows the first confirmed response on any page, without rewriting legacy records' do
      perform_attribution
      second = create(:message, conversation: conversation, account: account, inbox: inbox, message_type: :incoming,
                                content: 'Again', content_attributes: { in_reply_to: reply.reload.in_reply_to })
      originals = conversation.messages.pluck(:id, :content_attributes, :additional_attributes)
      Whatsapp::CampaignReplyPresenter.new([second]).perform
      expect(second.campaign_reply).to eq(kind: 'continuation')
      Whatsapp::CampaignReplyPresenter.new([reply]).perform
      expect(reply.campaign_reply).to include(kind: 'confirmed', title: campaign.title)
      expect(conversation.messages.pluck(:id, :content_attributes, :additional_attributes)).to eq(originals)
    end

    it 'shows a delivery only on its first confirmed reply even across separate threads' do
      perform_attribution
      later_conversation = create(:conversation, account: account, inbox: inbox, contact: contact, contact_inbox: contact_inbox)
      later_reply = create(:message, account: account, inbox: inbox, conversation: later_conversation, message_type: :incoming,
                                     sender: contact, source_id: 'wamid.OTHER_THREAD', content: 'I have another question')
      described_class.new(conversation: later_conversation, inbox: inbox,
                          message_payload: message_payload.merge(id: later_reply.source_id), outgoing_echo: false).perform
      Whatsapp::CampaignReplyPresenter.new([later_reply.reload]).perform
      expect(later_reply.campaign_reply).to eq(kind: 'continuation')
    end

    it 'leaves quotes of normal outgoing campaign messages unchanged' do
      perform_attribution
      target = conversation.messages.find_by!(source_id: context_id)
      target.update!(content_attributes: target.content_attributes.except('external_echo'))
      Whatsapp::CampaignReplyPresenter.new([reply.reload]).perform
      expect(reply.campaign_reply).to be_nil
    end

    it 'loads a page of campaign references with a bounded number of queries' do
      perform_attribution
      second = create(:message, conversation: conversation, account: account, inbox: inbox, message_type: :incoming,
                                content: 'Again', content_attributes: { in_reply_to: reply.reload.in_reply_to })
      one_queries = []
      many_queries = []
      ActiveSupport::Notifications.subscribed(->(*args) { one_queries << args.last[:sql] if args.last[:sql].start_with?('SELECT') },
                                              'sql.active_record') do
        Whatsapp::CampaignReplyPresenter.new([reply]).perform
      end
      ActiveSupport::Notifications.subscribed(->(*args) { many_queries << args.last[:sql] if args.last[:sql].start_with?('SELECT') },
                                              'sql.active_record') do
        Whatsapp::CampaignReplyPresenter.new([reply, second]).perform
      end
      expect(many_queries.size).to eq(one_queries.size)
      expect(many_queries.size).to be <= 5
    end

    it 'adds nothing when the campaign has no template' do
      campaign.update_columns(template_params: nil) # rubocop:disable Rails/SkipsModelValidations

      perform_attribution

      expect(conversation.reload.campaign_id).to eq(campaign.id)
      expect(conversation.messages.where(source_id: context_id)).to be_empty
    end
  end
end
