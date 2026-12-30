require 'rails_helper'

RSpec.describe 'WhatsApp reactions API', type: :request do
  let(:channel) { create(:channel_whatsapp, provider: 'whatsapp_cloud', validate_provider_config: false, sync_templates: false) }
  let(:account) { channel.account }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:conversation) { create(:conversation, account: account, inbox: channel.inbox) }
  let(:message) { create(:message, :incoming, account: account, inbox: channel.inbox, conversation: conversation, source_id: 'wamid.target') }
  let(:path) { "/api/v1/accounts/#{account.id}/conversations/#{conversation.display_id}/messages/#{message.id}/reaction" }

  before do
    stub_request(:post, "https://graph.facebook.com/v13.0/#{channel.provider_config['phone_number_id']}/messages")
      .to_return(status: 200, body: { messages: [{ id: 'sent' }] }.to_json, headers: { 'Content-Type' => 'application/json' })
  end

  [nil, 4, [], {}, 'hello', '👍❤️', '1'].each do |invalid|
    it "rejects malformed emoji #{invalid.inspect} at the request boundary" do
      post path, params: { emoji: invalid }, headers: admin.create_new_auth_token, as: :json
      expect(response).to have_http_status(:unprocessable_entity)
      expect(I18n.t('errors.whatsapp_reactions.invalid_emoji', locale: :en)).to eq('Choose a single emoji.')
      expect(message.reload.content_attributes).not_to have_key('whatsapp_reactions')
    end
  end

  ['🇪🇨', '👍🏽', '👨‍👩‍👧‍👦', ''].each do |emoji|
    it "accepts a complete emoji #{emoji.inspect} or explicit removal" do
      post path, params: { emoji: emoji }, headers: admin.create_new_auth_token, as: :json
      expect(response).to have_http_status(:ok)
      expect(response.parsed_body['reaction_only']).to be true
    end
  end

  it 'forbids an agent without conversation access' do
    post path, params: { emoji: '👍' }, headers: agent.create_new_auth_token, as: :json
    expect(response).to have_http_status(:unauthorized)
  end

  it 'allows an agent with inbox access' do
    create(:inbox_member, inbox: channel.inbox, user: agent)
    post path, params: { emoji: '👍' }, headers: agent.create_new_auth_token, as: :json
    expect(response).to have_http_status(:ok)
  end
end
