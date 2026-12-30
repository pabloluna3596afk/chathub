require 'rails_helper'

RSpec.describe 'Contact permission outputs', type: :request do
  let(:account) { create(:account, settings: { agent_contact_visibility: 'all', agent_contact_export: true }) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:contact) { create(:contact, account: account, email: 'private@local.test', phone_number: '+593991234567') }
  let(:conversation) { create(:conversation, account: account, contact: contact) }
  let(:export) do
    account.data_exports.create!(name: 'Contacts', initiated_by: agent, status: :completed, completed_at: Time.current,
                                 export_options: { column_names: ['email'] })
  end

  before do
    account.enable_features!('customer_data_export')
  end

  describe 'R14' do
    it 'creates and refreshes mentions while the user retains access' do
      create(:inbox_member, user: agent, inbox: conversation.inbox)
      expect do
        Conversations::UserMentionJob.perform_now([agent.id], conversation.id, account.id)
      end.to change(Mention, :count).by(1)
      mention = Mention.find_by!(user: agent, conversation: conversation)
      travel 1.minute do
        expect do
          Conversations::UserMentionJob.perform_now([agent.id], conversation.id, account.id)
        end.not_to change(Mention, :count)
        expect(mention.reload.mentioned_at).to be_within(1.second).of(Time.current)
      end
    end

    it 'revalidates every mention recipient at the final transport boundary' do
      create(:inbox_member, user: agent, inbox: conversation.inbox)
      payload = conversation.push_event_data.merge(account_id: account.id)
      conversation.inbox.inbox_members.find_by!(user: agent).destroy!
      expect(ActionCable.server).not_to receive(:broadcast).with(agent.pubsub_token, anything)
      expect(ActionCable.server).to receive(:broadcast).with(admin.pubsub_token, anything)
      ActionCableBroadcastJob.perform_now([agent.pubsub_token, admin.pubsub_token], Events::Types::CONVERSATION_MENTIONED, payload)
    end

    it 'does not store a pending mention after access is withdrawn' do
      expect do
        Conversations::UserMentionJob.perform_now([agent.id], conversation.id, account.id)
      end.not_to change(Mention, :count)
    end
  end
end
