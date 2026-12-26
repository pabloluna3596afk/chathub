require 'rails_helper'

RSpec.describe LabelLearning::StatsService do
  let(:account) { learning_account(labels: %w[uno dos tres]) }
  let(:uno) { account.labels.find_by(title: 'uno') }
  let(:dos) { account.labels.find_by(title: 'dos') }
  let(:tres) { account.labels.find_by(title: 'tres') }
  let(:inbox) { create(:inbox, account: account, channel: create(:channel_widget, account: account)) }
  let(:contact) { create(:contact, account: account) }
  let(:contact_inbox) { create(:contact_inbox, contact: contact, inbox: inbox) }
  let(:vector) { Array.new(256) { |i| i.zero? ? 1.0 : 0.0 } }
  let(:clock) { { at: Time.zone.parse('2026-12-01 10:00') } }

  def example(label_ids:, predicted: nil, hit: nil, learned_at: nil)
    conversation = create(:conversation, account: account, inbox: inbox, contact: contact, contact_inbox: contact_inbox)
    clock[:at] += 1.minute
    LabelLearning::Example.create!(account: account, conversation: conversation, embedding: vector, label_ids: label_ids,
                                   predicted_label_id: predicted, prediction_hit: hit, learned_at: learned_at || clock[:at])
  end

  def attempts(label, hits:, misses:, examples_of: label)
    hits.times { example(label_ids: [examples_of.id], predicted: label.id, hit: true) }
    misses.times { example(label_ids: [dos.id], predicted: label.id, hit: false) }
  end

  def row_for(label)
    described_class.new(account).call[:labels].find { |row| row[:label_id] == label.id }
  end

  it 'reports an account with nothing learned' do
    result = described_class.new(account).call

    expect(result).to include(overall_accuracy: nil, overall_attempts: 0, learned_conversations: 0)
    expect(result[:labels].map { |row| row[:status] }).to all(eq(:few_examples))
  end

  it 'marks a label ready from 80 % over at least 20 attempts' do
    attempts(uno, hits: 16, misses: 4)

    expect(row_for(uno)).to include(attempts: 20, hits: 16, accuracy: 0.8, status: :ready)
  end

  it 'keeps a label studying below 80 % or below 20 attempts' do
    attempts(uno, hits: 15, misses: 5)
    attempts(tres, hits: 10, misses: 0, examples_of: tres)

    expect(row_for(uno)[:status]).to eq(:studying)
    expect(row_for(tres)).to include(attempts: 10, accuracy: 1.0, status: :studying)
  end

  it 'reports too few examples when the label has fewer than 5, whatever its hit rate' do
    attempts(tres, hits: 0, misses: 0)
    example(label_ids: [tres.id], predicted: tres.id, hit: true)

    expect(row_for(tres)).to include(examples: 1, status: :few_examples)
  end

  it 'drops a ready label that falls under 80 % over its recent attempts' do
    attempts(uno, hits: 20, misses: 0)
    expect(row_for(uno)[:status]).to eq(:ready)

    attempts(uno, hits: 0, misses: 6)

    expect(row_for(uno)).to include(attempts: 26, hits: 20, status: :studying)
  end

  it 'forgets attempts older than the window' do
    attempts(uno, hits: 0, misses: 30)
    attempts(uno, hits: 50, misses: 0)

    expect(row_for(uno)).to include(attempts: 50, hits: 50, accuracy: 1.0, status: :ready)
  end

  it 'ignores attempts without a verdict and counts overall accuracy across labels' do
    attempts(uno, hits: 8, misses: 2)
    attempts(dos, hits: 5, misses: 5)
    example(label_ids: [uno.id], predicted: uno.id, hit: nil)

    result = described_class.new(account).call

    expect(result[:overall_attempts]).to eq(20)
    expect(result[:overall_accuracy]).to eq(0.65)
    expect(result[:learned_conversations]).to eq(21)
  end

  it 'does not read another account' do
    other = learning_account(labels: %w[uno dos])
    other_conversation = create(:conversation, account: other)
    LabelLearning::Example.create!(account: other, conversation: other_conversation, embedding: vector, label_ids: [other.labels.first.id],
                                   predicted_label_id: other.labels.first.id, prediction_hit: true, learned_at: Time.current)

    expect(described_class.new(account).call).to include(overall_attempts: 0, learned_conversations: 0)
  end
end
