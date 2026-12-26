require 'rails_helper'

RSpec.describe 'Api::V1::Accounts::Conversations::LabelSuggestions', type: :request do
  let(:account) { taught_account }
  let(:label_a) { account.labels.find_by(title: 'label-a') }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:outsider) { create(:user, account: account, role: :agent) }
  let(:chat) { proposable_chat(account, 'alpha') }
  let(:path) { "/api/v1/accounts/#{account.id}/conversations/#{chat.display_id}/label_suggestion" }

  before do
    stub_embeddings
    allow(Llm::Config).to receive(:api_key_configured?).and_return(true)
    allow(LabelLearning::Broadcast).to receive(:call)
    create(:inbox_member, user: agent, inbox: chat.inbox)
    LabelLearning::Suggestion.create!(account: account, conversation: chat, label_id: label_a.id, confidence: 0.9, status: :pending,
                                      calculated_at: Time.current)
  end

  it 'dismisses the proposal for the whole team and it does not come back' do
    delete path, headers: agent.create_new_auth_token, as: :json

    expect(response).to have_http_status(:ok)
    expect(LabelLearning::Suggestion.find_by(conversation_id: chat.id)).to be_dismissed
    expect(LabelLearning::SuggestionPayload.for(chat.reload)).to be_nil
    expect(LabelLearning::Broadcast).to have_received(:call)
    expect { LabelLearning::Suggester.new(chat).call }.not_to(change { LabelLearning::Suggestion.find_by(conversation_id: chat.id).status })
  end

  it 'labels nothing and sends nothing' do
    expect { delete path, headers: agent.create_new_auth_token, as: :json }.not_to(change { [chat.reload.label_list, chat.messages.count] })
  end

  it 'does not let an agent who cannot see the chat dismiss it' do
    delete path, headers: outsider.create_new_auth_token, as: :json

    expect(response).to have_http_status(:unauthorized)
    expect(LabelLearning::Suggestion.find_by(conversation_id: chat.id)).to be_pending
  end

  it 'does not reach a chat of another account' do
    other = learning_account
    stranger = create(:user, account: other, role: :administrator)

    delete "/api/v1/accounts/#{other.id}/conversations/#{chat.display_id}/label_suggestion", headers: stranger.create_new_auth_token, as: :json

    expect(response).to have_http_status(:not_found)
    expect(LabelLearning::Suggestion.find_by(conversation_id: chat.id)).to be_pending
  end

  describe 'the conversation payload' do
    it 'does not let an agent outside the inbox read the proposal' do
      get "/api/v1/accounts/#{account.id}/conversations/#{chat.display_id}", headers: outsider.create_new_auth_token, as: :json

      expect(response).to have_http_status(:unauthorized)
      expect(response.parsed_body).not_to have_key('label_suggestion')
    end

    it 'does not return the chat or proposal in the list of an agent outside the inbox' do
      get "/api/v1/accounts/#{account.id}/conversations", headers: outsider.create_new_auth_token, as: :json

      expect(response).to have_http_status(:ok)
      expect(response.parsed_body.dig('data', 'payload')).to be_empty
    end

    it 'carries the proposal only to those who can see the chat' do
      get "/api/v1/accounts/#{account.id}/conversations/#{chat.display_id}", headers: agent.create_new_auth_token, as: :json

      expect(response.parsed_body['label_suggestion']).to include('label_id' => label_a.id)
    end

    it 'carries nothing when the switch is off' do
      account.update!(label_suggestion_mode: 'off')

      get "/api/v1/accounts/#{account.id}/conversations/#{chat.display_id}", headers: agent.create_new_auth_token, as: :json

      expect(response.parsed_body['label_suggestion']).to be_nil
    end
  end
end
