require 'rails_helper'

RSpec.describe Migration::BackfillConversationLastMessageAtJob do
  let(:account) { create(:account) }
  let(:history) { create(:conversation, account: account) }
  let(:time) { Time.current.change(usec: 123_456) }

  it 'reconciles populated rows, skips private and activity messages, and preserves operational timestamps' do
    create(:message, conversation: history, account: account, created_at: time)
    create(:message, conversation: history, account: account, created_at: time + 1.hour, private: true)
    create(:message, conversation: history, account: account, created_at: time + 2.hours, message_type: :activity)
    history.update!(last_message_at: time - 1.day)
    original = history.reload.attributes.slice('last_activity_at', 'updated_at')
    empty = create(:conversation, account: account)
    create(:message, conversation: empty, account: account, private: true)

    2.times { described_class.perform_now(account) }

    expect(history.reload.last_message_at).to eq(time)
    expect(history.attributes.slice('last_activity_at', 'updated_at')).to eq(original)
    expect(empty.reload.last_message_at).to be_nil
  end

  it 'resumes after the last processed id and protects a newer writer' do
    create(:message, conversation: history, account: account, created_at: time)
    history.update!(last_message_at: time + 1.day)
    batch_tail = create_list(:conversation, described_class::BATCH_SIZE - 1, account: account).last
    next_conversation = create(:conversation, account: account)
    create(:message, conversation: next_conversation, account: account, created_at: time)
    next_conversation.update!(last_message_at: nil)

    account.update!(internal_attributes: {})
    expect { described_class.perform_now(account) }
      .to have_enqueued_job(described_class).with(account, batch_tail.id, next_conversation.id, enable_sort: true)
    expect(account.reload.last_message_sort_ready?).to be(false)
    expect(next_conversation.reload.last_message_at).to be_nil
    described_class.perform_now(account, batch_tail.id, next_conversation.id, enable_sort: true)

    expect(next_conversation.reload.last_message_at).to eq(time)
    expect(history.reload.last_message_at).to eq(time + 1.day)
    expect(account.reload.last_message_sort_ready?).to be(true)
  end

  it 'does not enable sorting after a partial range but enables it after a complete empty history' do
    account.update!(internal_attributes: { 'other_setting' => 'preserved' })
    described_class.perform_now(account, 0, 0)
    expect(account.reload.last_message_sort_ready?).to be(false)

    described_class.perform_now(account)
    expect(account.reload.last_message_sort_ready?).to be(true)
    expect(account.internal_attributes['other_setting']).to eq('preserved')
  end
end
