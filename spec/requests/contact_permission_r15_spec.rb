require 'rails_helper'

RSpec.describe 'Contact permission outputs', type: :request do
  let(:account) { create(:account, settings: { agent_contact_visibility: 'all', agent_contact_export: true }) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:contact) { create(:contact, account: account, email: 'private@local.test', phone_number: '+593991234567', document_number: '0102030405') }
  let(:conversation) { create(:conversation, account: account, contact: contact) }
  let(:export) do
    account.data_exports.create!(name: 'Contacts', initiated_by: agent, status: :completed, completed_at: Time.current,
                                 export_options: { column_names: ['email'] })
  end

  before do
    account.enable_features!('customer_data_export')
  end

  describe 'R15' do
    it 'preserves the same identity values and order for an administrator and an eligible agent' do
      columns = %w[contact_phone contact_email metrics:contact_id contact_name contact_document_number]
      [admin, agent].each do |user|
        builder = DataExports::Conversations::Rows.new(account: account, user: user, columns: columns)
        expect(builder.headers).to eq(columns)
        expect(builder.for_batch([conversation]).sole).to eq([contact.phone_number, contact.email, contact.id, contact.name, contact.document_number])
      end
    end

    it 'does not export contact identities outside the requester contact scope' do
      account.update!(settings: { agent_contact_visibility: 'inbox', agent_contact_export: true })
      builder = DataExports::Conversations::Rows.new(account: account, user: agent, columns: %w[contact_name contact_email contact_phone])
      expect(builder.for_batch([conversation]).sole).to eq([contact.name, nil, nil])
    end

    it 'uses explicit custom role permission even when the basic agent export permission is off' do
      account.enable_features!('custom_roles')
      account.update!(settings: { agent_contact_visibility: 'all', agent_contact_export: false })
      role = create(:custom_role, account: account, permissions: %w[conversation_manage contact_view_all contact_export])
      agent.account_users.find_by!(account: account).update!(custom_role: role)
      builder = DataExports::Conversations::Rows.new(account: account, user: agent, columns: %w[contact_email contact_name])
      expect(builder.for_batch([conversation]).sole).to eq([contact.email, contact.name])
    end

    it 'keeps headers and the customer name while blanking protected identity columns in preview' do
      account.enable_features!('custom_roles')
      role = create(:custom_role, account: account, permissions: ['conversation_manage'])
      agent.account_users.find_by!(account: account).update!(custom_role: role)
      create(:inbox_member, inbox: conversation.inbox, user: agent)
      columns = %w[display_id contact_name contact_email contact_phone contact_document_number metrics:contact_id]
      post "/api/v1/accounts/#{account.id}/data_exports/preview",
           headers: agent.create_new_auth_token, params: { data_type: 'conversations', columns: columns }, as: :json
      expect(response).to have_http_status(:ok)
      body = response.parsed_body
      expect(body['columns']).to eq(columns)
      expect(body['rows'].sole).to eq([conversation.display_id, contact.name, nil, nil, nil, nil])
    end
  end
end
