require 'rails_helper'

RSpec.describe 'Search conversation preview queries', type: :request do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:inbox) { create(:inbox, account: account, enable_auto_assignment: false) }
  let!(:conversations) do
    Array.new(4) do
      contact = create(:contact, account: account, name: 'previewneedle')
      conversation = create(:conversation, account: account, inbox: inbox, contact: contact)
      create(:message, account: account, inbox: inbox, conversation: conversation, sender: contact, content: 'Later', created_at: 1.hour.ago)
      create(:message, account: account, inbox: inbox, conversation: conversation, sender: contact, content: 'Earliest', created_at: 2.hours.ago)
      conversation
    end
  end

  ['', '/conversations'].each do |suffix|
    it "batches first-message previews for search#{suffix} without loading complete threads" do
      headers = admin.create_new_auth_token
      queries = []
      instantiated_messages = 0
      callback = lambda do |*args|
        payload = ActiveSupport::Notifications::Event.new(*args).payload
        queries << payload[:name] if payload[:sql] && !payload[:cached]
        instantiated_messages += payload[:record_count] if payload[:class_name] == 'Message'
      end

      ActiveSupport::Notifications.subscribed(callback, /\A(?:sql|instantiation)\.active_record\z/) do
        get "/api/v1/accounts/#{account.id}/search#{suffix}", params: { q: 'previewneedle' }, headers: headers, as: :json
      end

      expect(response).to have_http_status(:ok)
      payload = response.parsed_body.dig('payload', 'conversations')
      expect(payload.pluck('id')).to match_array(conversations.map(&:display_id))
      previews = payload.map { |row| [row.dig('message', 'content'), row.dig('contact', 'name')] }
      expect(previews).to all(eq(%w[Earliest previewneedle]))
      expect(instantiated_messages).to eq(conversations.size)
      expect(queries.count('Message Load')).to be <= 2
      expect(queries.count('Attachment Load')).to eq(1)
      expect(queries.count('ActiveStorage::Attachment Load')).to eq(1)
    end
  end
end
