require 'rails_helper'

RSpec.describe MessageFinder do
  let(:conversation) { create(:conversation) }
  let(:user) { create(:user, account: conversation.account) }

  after { Current.reset }

  it 'advances the cursor before private-note filtering and orders pages by id' do
    anchor = create(:message, conversation: conversation, account: conversation.account)
    now = Time.current
    rows = Array.new(200) do |index|
      { account_id: conversation.account_id, inbox_id: conversation.inbox_id, conversation_id: conversation.id,
        content: 'Hidden', private: true, message_type: 1, content_type: 0,
        created_at: now - index.seconds, updated_at: now }
    end
    ids = Message.insert_all!(rows).rows.flatten # rubocop:disable Rails/SkipsModelValidations
    visible = create(:message, conversation: conversation, account: conversation.account, created_at: 1.day.ago)
    Current.user = user
    allow(Conversations::PrivateNoteVisibility).to receive(:allowed?).and_return(false)

    first = described_class.new(conversation, after: anchor.id)
    expect(first.perform).to be_empty
    expect(first.next_after).to eq(ids[99])
    second = described_class.new(conversation, after: first.next_after)
    expect(second.perform).to be_empty
    expect(second.next_after).to eq(ids.last)
    last = described_class.new(conversation, after: second.next_after)
    expect(last.perform).to eq([visible])
    expect(last.next_after).to be_nil
  end

  it 'exposes the cursor in the authenticated messages response', type: :request do
    create(:inbox_member, inbox: conversation.inbox, user: user)
    anchor = create(:message, conversation: conversation, account: conversation.account)
    now = Time.current
    rows = Array.new(101) do
      { account_id: conversation.account_id, inbox_id: conversation.inbox_id, conversation_id: conversation.id,
        content: 'Message', private: false, message_type: 0, content_type: 0, created_at: now, updated_at: now }
    end
    ids = Message.insert_all!(rows).rows.flatten # rubocop:disable Rails/SkipsModelValidations

    get "/api/v1/accounts/#{conversation.account_id}/conversations/#{conversation.display_id}/messages",
        headers: user.create_new_auth_token, params: { after: anchor.id }

    expect(response).to have_http_status(:ok)
    expect(response.parsed_body.dig('meta', 'next_after')).to eq(ids[99])
    expect(response.parsed_body['payload'].map { |message| message['id'] }).to eq(ids.first(100))
  end
end
