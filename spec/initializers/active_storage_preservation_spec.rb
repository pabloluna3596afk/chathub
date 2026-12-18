require 'rails_helper'

RSpec.describe 'Active Storage retained safeguards', type: :request do
  let(:blob) do
    ActiveStorage::Blob.create_and_upload!(
      io: Rails.root.join('spec/assets/sample.png').open, filename: 'sample.png', content_type: 'image/png'
    )
  end

  it 'rejects multiple byte ranges while allowing a single bounded range' do
    get rails_storage_proxy_path(blob), headers: { 'Range' => 'bytes=0-1,3-4' }

    expect(response).to have_http_status(:range_not_satisfiable)

    get rails_storage_proxy_path(blob), headers: { 'Range' => 'bytes=0-3' }

    expect(response).to have_http_status(:partial_content)
    expect(response.body).to eq(blob.download.byteslice(0, 4))
  end

  it 'normalizes Opus for inline audio delivery without altering its bytes' do
    audio = ActiveStorage::Blob.create_and_upload!(
      io: StringIO.new('audio-payload'), filename: 'voice.ogg', content_type: 'application/octet-stream', identify: false
    )
    audio.update!(content_type: 'audio/opus')

    expect(audio.reload.content_type).to eq('audio/ogg')

    get rails_storage_proxy_path(audio)

    expect(response).to have_http_status(:success)
    expect(response.headers['Content-Disposition']).to start_with('inline;')
    expect(response.body).to eq('audio-payload')
  end

  it 'removes analyzer state supplied through an authenticated direct upload' do
    conversation = create(:conversation)
    admin = create(:user, account: conversation.account, role: :administrator)

    post api_v1_account_conversation_direct_uploads_path(account_id: conversation.account_id, conversation_id: conversation.display_id),
         headers: admin.create_new_auth_token,
         params: { blob: { filename: 'photo.png', byte_size: 4, checksum: 'CY9rzUYh03PK3k6DJie09g==', content_type: 'image/png',
                           metadata: { identified: true, analyzed: true, composed: true, caption: 'Photo' } } },
         as: :json

    expect(response).to have_http_status(:success)
    uploaded = ActiveStorage::Blob.find_signed!(response.parsed_body.fetch('signed_id'))
    expect(uploaded.metadata).to eq('caption' => 'Photo')
  end

  it 'reads supported legacy values without accepting serialized objects' do
    payload = { 'id' => 42, 'active' => true, 'name' => 'Contact' }

    expect(ActiveStorageLegacyMessageReader.load(Marshal.dump(payload))).to eq(payload)
    expect { ActiveStorageLegacyMessageReader.load(Marshal.dump(Object.new)) }.to raise_error do |error|
      expect(error.class.name).to eq('ActiveStorageLegacyMessageReader::UnsupportedFormat')
    end
  end
end
