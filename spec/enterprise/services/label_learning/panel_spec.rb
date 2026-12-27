require 'rails_helper'

RSpec.describe LabelLearning::Panel do
  let(:account) { learning_account(labels: %w[uno dos tres]) }
  let(:inbox) { create(:inbox, account: account, channel: create(:channel_widget, account: account)) }
  let(:contact) { create(:contact, account: account) }
  let(:contact_inbox) { create(:contact_inbox, contact: contact, inbox: inbox) }
  let(:vector) { Array.new(256) { |i| i.zero? ? 1.0 : 0.0 } }

  before { allow(Llm::Config).to receive(:api_key_configured?).and_return(true) }

  def example(label, hit: nil, predicted: nil)
    chat = create(:conversation, account: account, inbox: inbox, contact: contact, contact_inbox: contact_inbox)
    LabelLearning::Example.create!(account: account, conversation: chat, embedding: vector, label_ids: [label.id],
                                   predicted_label_id: predicted, prediction_hit: hit, learned_at: Time.current)
  end

  it 'is not available when the account cannot learn' do
    account.disable_features!('captain_integration')

    expect(described_class.new(account).call).to eq(available: false, mode: 'off')
  end

  it 'says nothing about accuracy when there is no attempt yet' do
    result = described_class.new(account).call

    expect(result).to include(available: true, mode: 'off', status: 'studying', overall_tenths: nil, overall_attempts: 0,
                              goal_tenths: 8, ready_count: 0, labels_total: 3)
    expect(result[:labels].pluck(:tenths)).to all(be_nil)
  end

  it 'reports tenths, readiness and the colour of each label, ready first' do
    uno = account.labels.find_by(title: 'uno')
    dos = account.labels.find_by(title: 'dos')
    5.times { example(dos) }
    20.times { example(uno, hit: true, predicted: uno.id) }

    result = described_class.new(account).call

    expect(result).to include(overall_tenths: 10, ready_count: 1)
    expect(result[:labels].first).to include(label_id: uno.id, tenths: 10, status: 'ready', color: uno.color)
    expect(result[:labels].map { |row| row[:status] }).to eq(%w[ready studying few_examples])
  end

  it 'is "active" once the switch is on and explains an account with fewer than two labels' do
    account.update!(settings: account.settings.merge('label_suggestion_mode' => 'ready'))
    account.labels.where.not(title: 'uno').destroy_all

    expect(described_class.new(account).call).to include(status: 'active', mode: 'ready', reason: 'few_labels')
  end

  it 'only reads the rows of its own account' do
    other = learning_account(labels: %w[uno dos])
    chat = create(:conversation, account: other, inbox: create(:inbox, account: other, channel: create(:channel_widget, account: other)))
    LabelLearning::Example.create!(account: other, conversation: chat, embedding: vector, label_ids: [other.labels.first.id],
                                   learned_at: Time.current)

    expect(described_class.new(account).call[:learned_conversations]).to eq(0)
  end
end
