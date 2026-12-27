require 'rails_helper'

RSpec.describe LabelLearning::SuggestionPayload do
  before do
    stub_embeddings
    allow(Llm::Config).to receive(:api_key_configured?).and_return(true)
  end

  let(:account) { taught_account }
  let(:label_a) { account.labels.find_by(title: 'label-a') }
  let(:chat) { proposable_chat(account, 'alpha') }

  def propose(conversation, label_id: label_a.id)
    LabelLearning::Suggestion.create!(account: account, conversation: conversation, label_id: label_id, confidence: 0.9,
                                      status: :pending, calculated_at: Time.current)
  end

  it 'shows the pending proposal of an open, unlabelled chat' do
    propose(chat)

    expect(described_class.for(chat)).to eq(label_id: label_a.id, confidence: 0.9)
  end

  it 'disappears when somebody labels the chat' do
    propose(chat)
    chat.update!(label_list: ['label-b'])

    expect(described_class.for(chat.reload)).to be_nil
  end

  it 'disappears when the chat is closed' do
    propose(chat)
    chat.resolved!

    expect(described_class.for(chat.reload)).to be_nil
  end

  it 'disappears when the switch is turned off' do
    propose(chat)
    account.update!(settings: account.settings.merge('label_suggestion_mode' => 'off'))

    expect(described_class.for(chat.reload)).to be_nil
  end

  it 'disappears after a ×, for everyone' do
    propose(chat).dismissed!

    expect(described_class.for(chat.reload)).to be_nil
  end

  it 'in "only ready" mode hides a label that went back to studying' do
    propose(chat)
    account.update!(settings: account.settings.merge('label_suggestion_mode' => 'ready'))
    Rails.cache.delete("label_learning:ready:#{account.id}")

    expect(described_class.for(chat.reload)).to be_nil
  end

  it 'is nil when the proposed label no longer exists' do
    propose(chat, label_id: label_a.id + 9999)

    expect(described_class.for(chat.reload)).to be_nil
  end
end
