require 'rails_helper'

RSpec.describe 'Search message payload queries', type: :request do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:inbox) { create(:inbox, account: account, enable_auto_assignment: false) }
  let(:headers) { admin.create_new_auth_token }
  let!(:messages) do
    Array.new(4) do
      conversation = create(:conversation, account: account, inbox: inbox)
      create(:message, account: account, inbox: inbox, conversation: conversation, sender: conversation.contact,
                       content: 'preloadneedle')
    end
  end

  before do
    create(:inbox_member, user: admin, inbox: inbox)
  end

  ['', '/messages'].each do |suffix|
    context "with search#{suffix}" do
      it 'loads message conversations and sender avatars in batches while preserving the payload' do
        queries = []
        callback = lambda do |*args|
          payload = ActiveSupport::Notifications::Event.new(*args).payload
          queries << payload[:name] unless payload[:cached]
        end

        ActiveSupport::Notifications.subscribed(callback, 'sql.active_record') do
          get "/api/v1/accounts/#{account.id}/search#{suffix}", params: { q: 'preloadneedle' }, headers: headers, as: :json
        end

        expect(response).to have_http_status(:ok)
        payload = response.parsed_body.dig('payload', 'messages')
        expect(payload.pluck('id')).to match_array(messages.map(&:id))
        messages.each do |message|
          expect(payload.find { |row| row['id'] == message.id }).to include(
            'content' => 'preloadneedle', 'conversation_id' => message.conversation.display_id,
            'sender' => include('id' => message.sender_id, 'name' => message.sender.name)
          )
        end
        expect(queries.count('Conversation Load')).to be <= (suffix.empty? ? 2 : 1)
        expect(queries.count('ActiveStorage::Attachment Load')).to be <= 1
      end
    end
  end
end
