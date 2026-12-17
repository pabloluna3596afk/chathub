require 'rails_helper'

RSpec.describe 'Canned response files', type: :request do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:blob) { ActiveStorage::Blob.create_and_upload!(io: StringIO.new('Guide'), filename: 'guide.txt', content_type: 'text/plain') }
  let(:endpoint) { "/api/v1/accounts/#{account.id}/canned_responses" }
  let(:saved_reply) do
    create(:canned_response, account: account, created_by: agent, visibility: :personal, approval_status: :approved, files: [blob])
  end

  it 'preserves variables and category while creating an approved response with reusable files' do
    post endpoint, headers: admin.create_new_auth_token, as: :json,
                   params: { short_code: 'delivery', content: 'Hello {{ contact.name }}', category: 'Shipping', files: [blob.signed_id] }

    expect(response).to have_http_status(:success)
    expect(response.parsed_body).to include('category' => 'Shipping', 'content' => 'Hello {{ contact.name }}', 'approval_status' => 'approved')
    expect(response.parsed_body.fetch('files').first).to include('signed_id' => blob.signed_id, 'filename' => 'guide.txt')
  end

  it 'requires approval again when an agent changes only the files' do
    patch "#{endpoint}/#{saved_reply.id}", headers: agent.create_new_auth_token, as: :json,
                                           params: { canned_response: { short_code: saved_reply.short_code }, files: [] }

    expect(response).to have_http_status(:success)
    expect(saved_reply.reload).to be_pending
    expect(saved_reply.files).not_to be_attached
  end

  it 'preserves files on a text-only update' do
    patch "#{endpoint}/#{saved_reply.id}", headers: admin.create_new_auth_token, as: :json,
                                           params: { content: 'Updated {{ contact.name }}' }

    expect(response).to have_http_status(:success)
    expect(saved_reply.reload.files.first.blob).to eq(blob)
  end

  it 'rejects a blob attached to another account without modifying the response' do
    foreign = create(:canned_response, files: [blob])
    post endpoint, headers: admin.create_new_auth_token, as: :json,
                   params: { short_code: 'foreign', content: 'Guide', files: [foreign.files.first.signed_id] }

    expect(response).to have_http_status(:unprocessable_entity)
    expect(account.canned_responses.where(short_code: 'foreign')).not_to exist
  end

  it 'does not disclose personal files to another agent through the usable index' do
    saved_reply
    other_agent = create(:user, account: account, role: :agent)
    get endpoint, headers: other_agent.create_new_auth_token, params: { usable: true }, as: :json

    expect(response).to have_http_status(:success)
    expect(response.parsed_body.map { |entry| entry['id'] }).not_to include(saved_reply.id)
  end

  it 'rejects malformed file lists at the request boundary' do
    [nil, 'invalid', [123], ['invalid']].each do |files|
      post endpoint, headers: admin.create_new_auth_token, as: :json,
                     params: { short_code: 'invalid', content: 'Guide', files: files }

      expect(response).to have_http_status(:unprocessable_entity)
    end
  end

  it 'rejects files over the permitted attachment count' do
    blobs = Array.new(Message::NUMBER_OF_PERMITTED_ATTACHMENTS + 1) do |index|
      ActiveStorage::Blob.create_and_upload!(io: StringIO.new('Guide'), filename: "guide-#{index}.txt", content_type: 'text/plain')
    end
    post endpoint, headers: admin.create_new_auth_token, as: :json,
                   params: { short_code: 'many', content: 'Guides', files: blobs.map(&:signed_id) }

    expect(response).to have_http_status(:unprocessable_entity)
  end

  it 'retains inline blob metadata and releases the attachment when its image is removed' do
    url = Rails.application.routes.url_helpers.rails_blob_url(blob, host: 'localhost')
    post endpoint, headers: admin.create_new_auth_token, as: :json,
                   params: { short_code: 'inline', content: "Hello ![](#{url})" }

    expect(response).to have_http_status(:success)
    expect(response.parsed_body.fetch('inline_images').first).to include('byte_size' => blob.byte_size, 'signed_id' => blob.signed_id)
    reply = account.canned_responses.find_by!(short_code: 'inline')
    expect(reply.inline_images).to be_attached

    patch "#{endpoint}/#{reply.id}", headers: admin.create_new_auth_token, as: :json, params: { content: 'Hello' }
    expect(response).to have_http_status(:success)
    expect(reply.reload.inline_images).not_to be_attached
  end

  it 'rejects a foreign blob referenced inside the content' do
    create(:canned_response, files: [blob])
    url = Rails.application.routes.url_helpers.rails_blob_url(blob, host: 'localhost')
    post endpoint, headers: admin.create_new_auth_token, as: :json,
                   params: { short_code: 'foreign-image', content: "Hello ![](#{url})" }

    expect(response).to have_http_status(:unprocessable_entity)
    expect(account.canned_responses.where(short_code: 'foreign-image')).not_to exist
  end
end
