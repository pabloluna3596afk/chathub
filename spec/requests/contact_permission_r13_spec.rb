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

  describe 'R13' do
    it 'filters presence using current settings on an already open channel' do
      cached_account = Account.find(account.id)
      channel = RoomChannel.allocate
      channel.instance_variable_set(:@current_account, cached_account)
      channel.instance_variable_set(:@current_user, agent)
      allow(channel).to receive(:pubsub_token).and_return(agent.pubsub_token)
      allow(OnlineStatusTracker).to receive(:get_available_contacts).with(account.id).and_return(contact.id.to_s => 'online')
      account.update!(settings: { agent_contact_visibility: 'inbox', agent_contact_export: false })
      expect(ActionCable.server).to receive(:broadcast).with(agent.pubsub_token, hash_including(data: hash_including(contacts: {})))
      channel.send(:broadcast_presence)
    end
  end
end
