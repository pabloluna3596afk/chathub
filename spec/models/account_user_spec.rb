# frozen_string_literal: true

require 'rails_helper'

RSpec.describe AccountUser do
  include ActiveJob::TestHelper

  let!(:account_user) { create(:account_user) }
  let!(:inbox) { create(:inbox, account: account_user.account) }

  describe 'notification_settings' do
    it 'gets created with the right default settings' do
      expect(account_user.user.notification_settings).not_to be_nil

      expect(account_user.user.notification_settings.first.email_conversation_creation?).to be(false)
      expect(account_user.user.notification_settings.first.email_conversation_assignment?).to be(true)
    end
  end

  describe 'permissions' do
    it 'returns the right permissions' do
      expect(account_user.permissions).to eq(['agent'])
    end

    it 'returns the right permissions for administrator' do
      account_user.administrator!
      expect(account_user.permissions).to eq(['administrator'])
    end
  end

  describe 'destroy call agent::destroy service' do
    it 'gets created with the right default settings' do
      create(:conversation, account: account_user.account, assignee: account_user.user, inbox: inbox)
      user = account_user.user

      expect(user.assigned_conversations.count).to eq(1)

      perform_enqueued_jobs do
        account_user.destroy!
      end

      expect(user.assigned_conversations.count).to eq(0)
    end
  end

  describe 'opportunity assignee cleanup' do
    it 'nullifies assignments only in the account the agent leaves' do
      user = account_user.user
      other_account = create(:account)
      create(:account_user, account: other_account, user: user)
      first_stage = create(:pipeline_stage, account: account_user.account)
      other_stage = create(:pipeline_stage, account: other_account)
      first_opportunity = create(:opportunity, account: account_user.account,
                                               contact: create(:contact, account: account_user.account), pipeline_stage: first_stage, assignee: user)
      other_opportunity = create(:opportunity, account: other_account,
                                               contact: create(:contact, account: other_account), pipeline_stage: other_stage, assignee: user)

      account_user.destroy!

      expect(first_opportunity.reload.assignee_id).to be_nil
      expect(other_opportunity.reload.assignee_id).to eq(user.id)
    end

    it 'skips the cleanup when the account was already deleted' do
      orphan = described_class.find(account_user.id)
      allow(orphan).to receive(:account).and_return(nil)

      expect { orphan.clear_opportunity_assignees }.not_to raise_error
      expect { orphan.send(:broadcast_opportunities_unassigned) }.not_to raise_error
    end
  end

  describe 'live update streams' do
    it 'notifies the open streams of the user when removed from the account' do
      expect { account_user.destroy! }
        .to have_broadcasted_to(RoomChannel.account_user_stream(account_user.account_id, account_user.user_id))
    end
  end

  describe 'filtered unread count invalidation' do
    let(:account) { create(:account) }
    let(:user) { create(:user) }
    let(:invalidator) { instance_double(Conversations::UnreadCounts::FilteredCountInvalidator, user_visibility_changed!: true) }

    before do
      allow(Conversations::UnreadCounts::FilteredCountInvalidator).to receive(:new).and_return(invalidator)
      allow(Rails.configuration.dispatcher).to receive(:dispatch)
    end

    it 'invalidates filtered counts when the user is added to an account' do
      create(:account_user, account: account, user: user)

      expect(invalidator).to have_received(:user_visibility_changed!).with(user_id: user.id)
    end

    it 'invalidates filtered counts when the user role changes' do
      account_user = create(:account_user, account: account, user: user)

      account_user.update!(role: :administrator)

      expect(invalidator).to have_received(:user_visibility_changed!).with(user_id: user.id).twice
      expect(Rails.configuration.dispatcher).to have_received(:dispatch).with(
        'account.cache_invalidated',
        kind_of(Time),
        account: account,
        cache_keys: account.cache_keys
      )
    end

    it 'invalidates filtered counts when the user is removed from an account' do
      account_user = create(:account_user, account: account, user: user)

      account_user.destroy!

      expect(invalidator).to have_received(:user_visibility_changed!).with(user_id: user.id).twice
    end
  end
end
