require 'rails_helper'

RSpec.describe 'Uploaded file account isolation', type: :request do
  let(:account) { create(:account) }
  let(:other_account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:blob) { get_blob_for('spec/assets/avatar.png', 'image/png') }
  let(:path) { "/api/v1/accounts/#{account.id}/canned_responses" }

  it 'rejects an unattached template file owned by another account' do
    blob.update!(metadata: { 'account_id' => other_account.id, 'whatsapp_header_media' => true })
    post path, headers: admin.create_new_auth_token,
               params: { canned_response: { short_code: 'file', content: 'File' }, files: [blob.signed_id] }, as: :json

    expect(response).to have_http_status(:unprocessable_entity)
    expect(blob.attachments).to be_empty
  end

  it 'accepts an unattached template file owned by the same account' do
    blob.update!(metadata: { 'account_id' => account.id, 'whatsapp_header_media' => true })
    post path, headers: admin.create_new_auth_token,
               params: { canned_response: { short_code: 'file', content: 'File' }, files: [blob.signed_id] }, as: :json

    expect(response).to have_http_status(:success)
    expect(account.canned_responses.last.files.blobs).to contain_exactly(blob)
  end
end
