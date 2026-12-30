require 'rails_helper'

RSpec.describe 'Label API', type: :request do
  let!(:account) { create(:account) }
  let!(:label) { create(:label, account: account) }
  let!(:conversation) { create(:conversation, account: account) }

  describe 'GET /api/v1/accounts/{account.id}/labels' do
    context 'when it is an unauthenticated user' do
      it 'returns unauthorized' do
        get "/api/v1/accounts/#{account.id}/labels"

        expect(response).to have_http_status(:unauthorized)
      end
    end

    context 'when it is an authenticated user' do
      let(:agent) { create(:user, account: account, role: :administrator) }

      it 'returns all the labels in account' do
        get "/api/v1/accounts/#{account.id}/labels",
            headers: agent.create_new_auth_token,
            as: :json

        expect(response).to have_http_status(:success)
        expect(response.body).to include(label.title)
      end
    end
  end

  describe 'GET /api/v1/accounts/{account.id}/labels/:id' do
    context 'when it is an unauthenticated user' do
      it 'returns unauthorized' do
        get "/api/v1/accounts/#{account.id}/labels/#{label.id}"

        expect(response).to have_http_status(:unauthorized)
      end
    end

    context 'when it is an authenticated user' do
      let(:admin) { create(:user, account: account, role: :administrator) }

      it 'shows the contact' do
        get "/api/v1/accounts/#{account.id}/labels/#{label.id}",
            headers: admin.create_new_auth_token,
            as: :json

        expect(response).to have_http_status(:success)
        expect(response.body).to include(label.title)
      end
    end
  end

  describe 'POST /api/v1/accounts/{account.id}/labels' do
    let(:valid_params) { { label: { title: 'test' } } }

    context 'when it is an unauthenticated user' do
      it 'returns unauthorized' do
        expect { post "/api/v1/accounts/#{account.id}/labels", params: valid_params }.not_to change(Label, :count)

        expect(response).to have_http_status(:unauthorized)
      end
    end

    context 'when it is an authenticated user' do
      let(:admin) { create(:user, account: account, role: :administrator) }

      it 'creates the contact' do
        expect do
          post "/api/v1/accounts/#{account.id}/labels", headers: admin.create_new_auth_token,
                                                        params: valid_params
        end.to change(Label, :count).by(1)

        expect(response).to have_http_status(:success)
      end
    end
  end

  describe 'PATCH /api/v1/accounts/{account.id}/labels/:id' do
    let(:valid_params) { { title: 'Test_2' }  }

    context 'when it is an unauthenticated user' do
      it 'returns unauthorized' do
        put "/api/v1/accounts/#{account.id}/labels/#{label.id}",
            params: valid_params

        expect(response).to have_http_status(:unauthorized)
      end
    end

    context 'when it is an authenticated user' do
      let(:admin) { create(:user, account: account, role: :administrator) }

      it 'updates the label' do
        patch "/api/v1/accounts/#{account.id}/labels/#{label.id}",
              headers: admin.create_new_auth_token,
              params: valid_params,
              as: :json

        expect(response).to have_http_status(:success)
        expect(label.reload.title).to eq('test_2')
      end
    end
  end

  describe 'DELETE /api/v1/accounts/{account.id}/labels/:id' do
    context 'when it is an unauthenticated user' do
      it 'returns unauthorized' do
        delete "/api/v1/accounts/#{account.id}/labels/#{label.id}"

        expect(response).to have_http_status(:unauthorized)
      end
    end

    context 'when it is an authenticated user' do
      let(:admin) { create(:user, account: account, role: :administrator) }

      it 'deletes the label and its associations in the request' do
        label_deleted_at = 1.second.from_now
        conversation.label_list.add(label.title)
        conversation.save!

        clear_enqueued_jobs

        travel_to(label_deleted_at) do
          delete "/api/v1/accounts/#{account.id}/labels/#{label.id}", headers: admin.create_new_auth_token, as: :json
        end

        expect(response).to have_http_status(:ok)
        expect(Label.exists?(label.id)).to be(false)
        expect(conversation.reload.label_list).not_to include(label.title)
        expect(conversation.cached_label_list).not_to include(label.title)
        expect(Labels::RemoveAssociationsJob).not_to have_been_enqueued
      end

      it 'rolls back association removal when cleanup fails' do
        conversation.update!(label_list: [label.title])
        contact = conversation.contact
        contact.update!(label_list: [label.title])
        cleanup = Labels::DestroyService.new(label_title: label.title, account_id: account.id, label_deleted_at: 1.second.from_now)
        allow(Labels::DestroyService).to receive(:new).and_return(cleanup)
        allow(cleanup).to receive(:perform).and_wrap_original do |original|
          original.call
          label.errors.add(:base, 'Cannot delete')
          raise ActiveRecord::RecordInvalid, label
        end

        delete "/api/v1/accounts/#{account.id}/labels/#{label.id}", headers: admin.create_new_auth_token, as: :json

        expect(response).to have_http_status(:unprocessable_entity)
        expect(Label.exists?(label.id)).to be(true)
        expect(conversation.reload.label_list).to include(label.title)
        expect(conversation.cached_label_list).to include(label.title)
        expect(contact.reload.label_list).to include(label.title)
      end
    end
  end

  describe 'POST /api/v1/accounts/{account.id}/labels/deletion_preview' do
    let(:admin) { create(:user, account: account, role: :administrator) }
    let(:path) { "/api/v1/accounts/#{account.id}/labels/deletion_preview" }

    it 'requires authentication' do
      post path, params: { ids: [label.id] }, as: :json

      expect(response).to have_http_status(:unauthorized)
    end

    it 'rejects an agent' do
      agent = create(:user, account: account, role: :agent)
      post path, params: { ids: [label.id] }, headers: agent.create_new_auth_token, as: :json

      expect(response).to have_http_status(:unauthorized)
    end

    it 'rejects labels belonging to another account' do
      other = create(:label)
      post path, params: { ids: [label.id, other.id] }, headers: admin.create_new_auth_token, as: :json

      expect(response).to have_http_status(:not_found)
    end

    [nil, [], ['1'], [0], [true], '1'].each do |ids|
      it "rejects invalid ids #{ids.inspect}" do
        post path, params: { ids: ids }, headers: admin.create_new_auth_token, as: :json

        expect(response).to have_http_status(:unprocessable_entity)
      end
    end

    it 'counts distinct records and names only matching automations and macros in this account' do
      second = create(:label, account: account)
      conversation.update!(label_list: [label.title, second.title])
      conversation.contact.update!(label_list: [label.title, second.title])
      create(:conversation, label_list: [label.title])
      rule = create(:automation_rule, account: account, actions: [{ action_name: 'add_label', action_params: [label.title] }])
      contact_rule = create(:automation_rule, account: account, name: 'VIP contacts',
                                              conditions: [{ attribute_key: 'contact_labels', filter_operator: 'equal_to', values: [second.title] }])
      macro = create(:macro, account: account, actions: [{ action_name: 'remove_label', action_params: [second.title] }])
      create(:macro, actions: macro.actions)
      create(:macro, account: account, actions: [{ action_name: 'send_message', action_params: [label.title] }])

      post path, params: { ids: [label.id, second.id, label.id] }, headers: admin.create_new_auth_token, as: :json

      expect(response).to have_http_status(:ok)
      expect(response.parsed_body).to include('contacts' => 1, 'conversations' => 1)
      expect(response.parsed_body['labels'].pluck('id')).to contain_exactly(label.id, second.id)
      expect(response.parsed_body['automations'].pluck('name')).to contain_exactly(rule.name, contact_rule.name)
      expect(response.parsed_body['macros']).to eq([{ 'id' => macro.id, 'name' => macro.name }])
      expect(Label.exists?(label.id)).to be(true)
    end
  end

  describe 'GET /api/v1/accounts/{account.id}/labels/conversation_counts' do
    it 'returns unauthorized without a user' do
      get "/api/v1/accounts/#{account.id}/labels/conversation_counts"

      expect(response).to have_http_status(:unauthorized)
    end

    it 'returns the counts the agent can see, by label id' do
      agent = create(:user, account: account, role: :agent)
      visible = create(:conversation, account: account, label_list: [label.title])
      create(:conversation, account: account, label_list: [label.title])
      create(:inbox_member, user: agent, inbox: visible.inbox)

      get "/api/v1/accounts/#{account.id}/labels/conversation_counts", headers: agent.create_new_auth_token, as: :json

      expect(response).to have_http_status(:success)
      expect(response.parsed_body).to eq('payload' => { label.id.to_s => 1 })
    end
  end
end
