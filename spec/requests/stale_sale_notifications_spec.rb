require 'rails_helper'

# A sale without conversation is the primary actor of its alert: every reader of notifications must cope with it.
RSpec.describe 'Notifications of sales without conversation', type: :request do
  let(:account) { create(:account).tap { |record| record.enable_features!('sales_pipeline') } }
  let(:inbox) { create(:inbox, account: account) }
  let(:agent) { create(:user, account: account, role: :agent).tap { |user| create(:inbox_member, user: user, inbox: inbox) } }
  let(:contact) { create(:contact, account: account, name: 'Walk in') }
  let(:stage) { travel_to(1.month.ago) { create(:pipeline_stage, account: account, name: 'Quote', stale_after_days: 5) } }
  let(:sale) do
    create(:opportunity, account: account, contact: contact, pipeline_stage: stage, assignee: agent, inbox_id: inbox.id,
                         stage_entered_at: 5.days.ago - 1.minute)
  end
  let(:notification) do
    Opportunities::StaleAlertService.new(opportunity: sale).perform
    agent.notifications.opportunity_stale.sole
  end
  let(:path) { "/api/v1/accounts/#{account.id}/notifications" }
  let(:sale_url) { "/app/accounts/#{account.id}/sales?opportunity=#{sale.id}" }

  def listed
    get path, headers: agent.create_new_auth_token
    expect(response).to have_http_status(:ok)
    response.parsed_body.dig('data', 'payload').sole
  end

  it 'lists it shaped like a conversation but without an id that clients could open as one' do
    notification

    expect(listed).to include('available' => true, 'primary_actor_type' => 'Opportunity', 'primary_actor_id' => sale.id,
                              'push_message_body' => "Walk in's sale has been in Quote for 5 days")
    expect(listed['primary_actor']).to include('id' => nil, 'inbox_id' => inbox.id)
    expect(listed.dig('primary_actor', 'meta', 'sender', 'name')).to eq('Walk in')
    expect(notification.push_event_data[:primary_actor]).to include(id: nil)
    expect(notification.fcm_push_data).to include(primary_actor_type: 'Opportunity', primary_actor: { 'id' => nil })
  end

  it 'hides it, and rejects changes, once the agent loses the inbox or the account loses Sales' do
    notification
    account.disable_features!('sales_pipeline')
    get path, headers: agent.create_new_auth_token
    expect(response.parsed_body.dig('data', 'payload')).to be_empty

    account.enable_features!('sales_pipeline')
    inbox.inbox_members.destroy_all
    expect(listed).to include('available' => false)
    expect(listed).not_to have_key('primary_actor')
    patch "#{path}/#{notification.id}", headers: agent.create_new_auth_token
    expect(response).to have_http_status(:not_found)
  end

  it 'removes sales alerts from the list and count while Sales is off, with and without a conversation' do
    unlinked = notification
    conversation = create(:conversation, account: account, inbox: inbox)
    linked_sale = create(:opportunity, account: account, pipeline_stage: stage, contact: conversation.contact, conversation: conversation)
    linked = create(:notification, account: account, user: agent, primary_actor: conversation, secondary_actor: linked_sale,
                                   notification_type: 'opportunity_stale', meta: { days: 5, stage: 'Quote' })
    other = create(:notification, account: account, user: agent, primary_actor: conversation)
    account.disable_features!('sales_pipeline')

    get path, headers: agent.create_new_auth_token
    expect(response.parsed_body.dig('data', 'payload').pluck('id')).to eq([other.id])
    expect(response.parsed_body.dig('data', 'meta', 'unread_count')).to eq(1)
    get "#{path}/unread_count", headers: agent.create_new_auth_token
    expect(response.parsed_body).to eq(1)

    account.enable_features!('sales_pipeline')
    get path, headers: agent.create_new_auth_token
    expect(response.parsed_body.dig('data', 'payload').pluck('id')).to contain_exactly(unlinked.id, linked.id, other.id)
  end

  it 'removes the linked alert when its sale is deleted, preserving the conversation and its other notifications' do
    conversation = create(:conversation, account: account, inbox: inbox, contact: contact)
    sale.update!(conversation: conversation)
    linked = notification
    other = create(:notification, account: account, user: agent, primary_actor: conversation)

    perform_enqueued_jobs(only: ActiveRecord::DestroyAssociationAsyncJob) { sale.destroy! }

    expect(Notification.exists?(linked.id)).to be(false)
    expect(Notification.exists?(other.id)).to be(true)
    expect(Conversation.exists?(conversation.id)).to be(true)
  end

  it 'marks only this notification as read' do
    other = create(:notification, account: account, user: agent, primary_actor: create(:conversation, account: account, inbox: inbox))

    post "#{path}/read_all", params: { primary_actor_type: 'Opportunity', primary_actor_id: notification.primary_actor_id },
                             headers: agent.create_new_auth_token

    expect(response).to have_http_status(:ok)
    expect(notification.reload.read_at).to be_present
    expect(other.reload.read_at).to be_nil
  end

  it 'does not treat a conversation with the same id as a duplicate' do
    conversation = create(:conversation, account: account, inbox: inbox, id: sale.id + 100_000)
    other = create(:notification, account: account, user: agent, primary_actor: conversation)
    other.update_column(:primary_actor_id, sale.id) # rubocop:disable Rails/SkipsModelValidations

    Notification::RemoveDuplicateNotificationJob.perform_now(notification)

    expect(Notification.where(id: [other.id, notification.id]).count).to eq(2)
  end

  it 'reopens after being snoozed and disappears with the sale' do
    notification.update!(snoozed_until: 1.minute.ago)
    Notification::ReopenSnoozedNotificationsJob.perform_now
    expect(notification.reload.snoozed_until).to be_nil

    perform_enqueued_jobs { sale.destroy! }
    expect(Notification.exists?(notification.id)).to be(false)
  end

  it 'links the browser push to the sale' do
    allow(VapidService).to receive_messages(public_key: 'public', private_key: 'private')
    allow(WebPush).to receive(:payload_send)
    create(:notification_subscription, user: agent)

    Notification::PushNotificationService.new(notification: notification).perform

    expect(WebPush).to have_received(:payload_send) do |payload|
      expect(JSON.parse(payload[:message])).to include('title' => "Walk in's sale has been in Quote for 5 days", 'url' => end_with(sale_url))
    end
  end

  it 'emails a link to the sale, or to the conversation with the sale panel open' do
    allow(ENV).to receive(:fetch).and_call_original
    allow(ENV).to receive(:fetch).with('SMTP_ADDRESS', nil).and_return('smtp.example.com')
    mailer = AgentNotifications::ConversationNotificationsMailer.with(account: account)

    email = mailer.proactive_alert(notification)
    expect(email.to).to eq([agent.email])
    expect(email.body.decoded).to include(sale_url, 'Open sale')

    conversation = create(:conversation, account: account, inbox: inbox, contact: contact)
    linked = create(:notification, account: account, user: agent, primary_actor: conversation, secondary_actor: sale,
                                   notification_type: 'opportunity_stale', meta: { days: 1, stage: 'Quote' })
    email = mailer.proactive_alert(linked)
    expect(email.subject).to eq("Walk in's sale has been in Quote for 1 day")
    expect(email.body.decoded).to include("/conversations/#{conversation.display_id}?panel=sale", 'Open conversation')
  end
end
