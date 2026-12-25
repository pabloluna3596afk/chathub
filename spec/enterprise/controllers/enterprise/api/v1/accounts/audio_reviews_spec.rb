require 'rails_helper'

RSpec.describe 'Audio review API', type: :request do
  let(:account) { create(:account, audio_transcriptions: true) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:conversation) { create(:conversation, account: account, status: :open) }
  let(:message) { create(:message, account: account, conversation: conversation, sender: conversation.contact, message_type: :incoming) }
  let(:attachment) do
    message.attachments.create!(account: account, file_type: :audio, file: fixture_file_upload('spec/assets/sample.mp3'))
  end
  let(:endpoint) { "/api/v1/accounts/#{account.id}/conversations/#{conversation.display_id}/review_audio" }
  let(:review) { { 'locale' => 'en', 'lines' => [{ 'kind' => 'summary', 'text' => 'The customer says thank you.' }] } }

  it 'requires authentication' do
    post endpoint, params: { attachment_id: attachment.id }, as: :json
    expect(response).to have_http_status(:unauthorized)
  end

  it 'requires access to the account and conversation' do
    outsider = create(:user, account: create(:account), role: :agent)
    post endpoint, params: { attachment_id: attachment.id }, headers: outsider.create_new_auth_token, as: :json
    expect(response).to have_http_status(:unauthorized)
  end

  it 'does not accept an attachment from another conversation' do
    other_message = create(:message, account: account)
    other_attachment = other_message.attachments.create!(account: account, file_type: :audio)
    post endpoint, params: { attachment_id: other_attachment.id }, headers: admin.create_new_auth_token, as: :json
    expect(response).to have_http_status(:not_found)
  end

  it 'does not accept a non-audio attachment' do
    other_attachment = message.attachments.create!(account: account, file_type: :image)
    post endpoint, params: { attachment_id: other_attachment.id }, headers: admin.create_new_auth_token, as: :json
    expect(response).to have_http_status(:not_found)
  end

  it 'rejects malformed attachment ids at the request boundary' do
    ['1', [1], { id: 1 }, -1, true].each do |invalid_id|
      post endpoint, params: { attachment_id: invalid_id }, headers: admin.create_new_auth_token, as: :json
      expect(response).to have_http_status(:unprocessable_entity)
      expect(response.parsed_body['error']).to eq('invalid_attachment_id')
    end
  end

  it 'rejects an outgoing recording even if the caller can see the conversation' do
    message.update!(message_type: :outgoing)
    post endpoint, params: { attachment_id: attachment.id }, headers: admin.create_new_auth_token, as: :json
    expect(response).to have_http_status(:unprocessable_entity)
    expect(response.parsed_body['error']).to eq('audio_review_unavailable')
  end

  it 'returns the existing account-disabled behavior' do
    account.update!(audio_transcriptions: false)
    post endpoint, params: { attachment_id: attachment.id }, headers: admin.create_new_auth_token, as: :json
    expect(response).to have_http_status(:unprocessable_entity)
    expect(response.parsed_body['error']).to eq('feature_disabled')
  end

  it 'returns a saved review without another AI operation' do
    attachment.update!(meta: { 'transcribed_text' => 'Thank you.', 'audio_review' => review })
    expect(Captain::AudioReviewService).not_to receive(:new)
    post endpoint, params: { attachment_id: attachment.id }, headers: admin.create_new_auth_token, as: :json
    expect(response).to have_http_status(:ok)
    expect(response.parsed_body).to include('review' => review, 'transcriptions' => 'Thank you.')
  end
end
