require 'rails_helper'

RSpec.describe Notification::PushTestService do
  describe 'credential privacy' do
    let(:user) { create(:user) }
    let(:subscription) do
      create(:notification_subscription, user: user, subscription_type: :browser_push,
                                         subscription_attributes: {
                                           'endpoint' => 'https://fcm.googleapis.com/SECRET-ENDPOINT',
                                           'p256dh' => 'SECRET-PUBLIC-KEY', 'auth' => 'SECRET-AUTH'
                                         })
    end
    let(:service) { described_class.new(user: user, subscription_ids: [subscription.id]) }

    before do
      allow(VapidService).to receive_messages(public_key: 'public', private_key: 'private')
    end

    it 'redacts subscription credentials from provider errors' do
      allow(WebPush).to receive(:payload_send).and_raise(StandardError,
                                                         'Rejected https://fcm.googleapis.com/SECRET-ENDPOINT SECRET-PUBLIC-KEY SECRET-AUTH')

      result = service.perform.first

      expect(result[:status]).to eq(:failure)
      expect(result[:device]).to eq('fcm.googleapis.com')
      expect(result[:message]).to include('Rejected', '[REDACTED]')
      expect(result.to_json).not_to include('SECRET-ENDPOINT', 'SECRET-PUBLIC-KEY', 'SECRET-AUTH')
    end

    it 'does not expose a malformed endpoint in the device column' do
      subscription.update_columns(subscription_attributes: { 'endpoint' => 'SECRET INVALID ENDPOINT' }) # rubocop:disable Rails/SkipsModelValidations
      allow(WebPush).to receive(:payload_send).and_raise(StandardError, 'Invalid endpoint')

      result = service.perform.first

      expect(result[:status]).to eq(:skipped)
      expect(result.to_json).not_to include('SECRET INVALID ENDPOINT')
    end

    it 'never sends to subscriptions owned by another user' do
      other_subscription = create(:notification_subscription)
      allow(WebPush).to receive(:payload_send)

      result = described_class.new(user: user, subscription_ids: [other_subscription.id]).perform

      expect(result).to be_empty
      expect(WebPush).not_to have_received(:payload_send)
    end
  end

  context 'with supported endpoints' do
    let(:user) { create(:user) }

    before { allow(WebPush).to receive(:payload_send).and_return(true) }

    it 'sends a test push to a supported browser push endpoint' do
      subscription = create(:notification_subscription, user: user)

      with_modified_env VAPID_PUBLIC_KEY: 'test' do
        results = described_class.new(user: user, subscription_ids: [subscription.id]).perform

        expect(results.first[:status]).to eq(:success)
        expect(WebPush).to have_received(:payload_send)
      end
    end

    it 'skips a browser push subscription with an unsupported endpoint' do
      subscription = create(:notification_subscription, user: user)
      subscription.update_columns(subscription_attributes: { endpoint: 'https://example.com/push', auth: 'test' }) # rubocop:disable Rails/SkipsModelValidations

      with_modified_env VAPID_PUBLIC_KEY: 'test' do
        results = described_class.new(user: user, subscription_ids: [subscription.id]).perform

        expect(results.first[:status]).to eq(:skipped)
        expect(WebPush).not_to have_received(:payload_send)
        expect(subscription.reload).to be_present
      end
    end
  end
end
