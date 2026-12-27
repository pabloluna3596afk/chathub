require 'rails_helper'

RSpec.describe 'Account boundaries for reviewed endpoints', type: :request do
  let(:account) { create(:account) }
  let(:other_account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }

  [
    [:get, 'settings_presets', { area: 'labels' }],
    [:post, 'settings_presets', { area: 'labels', preset_ids: ['vip'] }],
    [:get, 'contacts/1/duplicates', {}],
    [:post, 'actions/contact_merge', { base_contact_id: 1, mergee_contact_id: 2 }],
    [:get, 'conversations/1/messages/preview', {}],
    [:post, 'conversations/1/review_audio', { attachment_id: 1 }],
    [:post, 'conversations/1/transcribe_audio', { attachment_id: 1 }],
    [:get, 'labels/conversation_counts', {}],
    [:post, 'integrations/shopify/link_preview', { nonce: 'unavailable' }],
    [:get, 'captain/usage_breakdown', { include_idle: true }],
    [:get, 'captain/documents', { search: 'customer' }],
    [:get, 'captain/assistant_responses', { search: 'customer' }],
    [:get, 'captain/faq_suggestions', { search: 'customer' }]
  ].each do |method, endpoint, parameters|
    it "rejects #{method.to_s.upcase} #{endpoint} for an administrator of a different account" do
      public_send(method, "/api/v1/accounts/#{other_account.id}/#{endpoint}", params: parameters,
                                                                              headers: admin.create_new_auth_token, as: :json)

      expect(response).to have_http_status(:unauthorized)
    end
  end
end
