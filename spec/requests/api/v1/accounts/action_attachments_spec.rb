require 'rails_helper'

RSpec.describe 'Macro and automation attachment ownership', type: :request do
  let(:account) { create(:account) }
  let(:administrator) { create(:user, account: account, role: :administrator) }
  let(:blob) { get_blob_for(Rails.root.join('spec/assets/avatar.png'), 'image/png') }
  let(:other_blob) { get_blob_for(Rails.root.join('spec/assets/avatar.png'), 'image/png') }
  let(:other_macro) { create(:macro) }
  let(:url) { "/api/v1/accounts/#{account.id}/#{resource}/#{record.id}" }

  shared_examples 'checking every attachment' do
    before do
      record.files.attach(blob)
      record.update!(actions: [{ action_name: 'send_attachment', action_params: [blob.id] }])
      other_macro.files.attach(other_blob)
    end

    it 'rejects a foreign blob after an existing attachment without changing the saved actions' do
      original_actions = record.actions

      put url, headers: administrator.create_new_auth_token,
               params: { actions: [{ action_name: 'send_attachment', action_params: [blob.id, other_blob.id] }] }, as: :json

      expect(response).to have_http_status(:unprocessable_entity)
      expect(response.parsed_body['error']).to eq(I18n.t('errors.attachments.invalid'))
      expect(record.reload.actions).to eq(original_actions)
      expect(record.files.blobs).to contain_exactly(blob)
    end

    it 'rejects a foreign signed blob after an existing attachment' do
      put url, headers: administrator.create_new_auth_token,
               params: { actions: [{ action_name: 'send_attachment', action_params: [blob.id, other_blob.signed_id] }] }, as: :json

      expect(response).to have_http_status(:unprocessable_entity)
      expect(record.reload.actions.first['action_params']).to eq([blob.id])
    end

    it 'preserves all permitted attachments in one action' do
      fresh_blob = get_blob_for(Rails.root.join('spec/assets/avatar.png'), 'image/png')

      put url, headers: administrator.create_new_auth_token,
               params: { actions: [{ action_name: 'send_attachment', action_params: [fresh_blob.signed_id, blob.id] }] }, as: :json

      expect(response).to have_http_status(:success)
      expect(record.reload.actions.first['action_params']).to eq([fresh_blob.id, blob.id])
      expect(record.files.blobs).to contain_exactly(blob, fresh_blob)
    end

    it 'delivers only the saved attachment when a foreign addition is rejected' do
      put url, headers: administrator.create_new_auth_token,
               params: { actions: [{ action_name: 'send_attachment', action_params: [blob.id, other_blob.id] }] }, as: :json

      conversation = create(:conversation, account: account)
      if record.is_a?(Macro)
        Macros::ExecutionService.new(record.reload, conversation, administrator).perform
      else
        AutomationRules::ActionService.new(record.reload, account, conversation).perform
      end

      expect(conversation.messages.outgoing.sole.attachments.map { |attachment| attachment.file.blob_id }).to eq([blob.id])
    end
  end

  context 'with a macro' do
    let(:resource) { 'macros' }
    let(:record) { create(:macro, account: account, created_by: administrator) }

    it_behaves_like 'checking every attachment'
  end

  context 'with an automation rule' do
    let(:resource) { 'automation_rules' }
    let(:record) { create(:automation_rule, account: account) }

    it_behaves_like 'checking every attachment'
  end
end
