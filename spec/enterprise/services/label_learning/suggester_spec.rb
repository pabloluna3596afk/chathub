require 'rails_helper'

RSpec.describe LabelLearning::Suggester do
  let!(:embedding_calls) { stub_embeddings }
  let(:account) { taught_account }
  let(:label_a) { account.labels.find_by(title: 'label-a') }

  before do
    allow(Llm::Config).to receive(:api_key_configured?).and_return(true)
    Redis::Alfred.delete("label_learning:cooldown:#{account.id}")
    allow(LabelLearning::Broadcast).to receive(:call)
    embedding_calls.clear
  end

  def suggestion_for(chat)
    LabelLearning::Suggestion.find_by(conversation_id: chat.id)
  end

  def run(chat)
    described_class.new(chat).call
    suggestion_for(chat)
  end

  describe 'a proposal' do
    it 'proposes the label of similar chats and stores nothing of the text' do
      chat = proposable_chat(account, 'alpha')

      row = run(chat)

      expect(row).to be_pending
      expect(row.label_id).to eq(label_a.id)
      expect(row.confidence).to be >= LabelLearning::Rules::MIN_CONFIDENCE
      expect(row.attributes.keys).not_to include('content', 'text')
      expect(chat.reload.label_list).to be_empty
    end

    it 'tells the dashboards through the broadcast' do
      run(proposable_chat(account, 'alpha'))

      expect(LabelLearning::Broadcast).to have_received(:call).once
    end

    it 'keeps one proposal per chat and does not recalculate on every message' do
      chat = proposable_chat(account, 'alpha')
      run(chat)
      chat.messages.create!(account: account, inbox: chat.inbox, message_type: :incoming, content: 'otra cosa alpha')

      expect { 3.times { described_class.new(chat).call } }.not_to(change { [LabelLearning::Suggestion.count, embedding_calls.size] })
    end

    it 'only looks at a chat the team can still label: open and without labels' do
      closed = proposable_chat(account, 'alpha')
      closed.resolved!
      labelled = proposable_chat(account, 'alpha')
      labelled.update!(label_list: ['label-b'])

      expect(run(closed)).to be_nil
      expect(run(labelled)).to be_nil
    end

    it 'never proposes one chat in five, so that part of the hit rate stays blind' do
      chat = labelled_conversation(account, 'alpha', nil)
      chat = labelled_conversation(account, 'alpha', nil) until (chat.id % LabelLearning::Rules::HOLDOUT_EVERY).zero?

      expect(run(chat)).to be_nil
      expect(embedding_calls).to be_empty
    end

    it 'does not propose when the earlier chats disagree about the label' do
      split = learning_account
      split.update!(settings: split.settings.merge('label_suggestion_mode' => 'all'))
      6.times { learn(labelled_conversation(split, 'alpha', ['label-a'])) }
      6.times { learn(labelled_conversation(split, 'alpha', ['label-b'])) }

      row = run(proposable_chat(split, 'alpha'))

      expect(row).to be_unmatched
      expect(row.label_id).to be_nil
    end
  end

  describe 'the switch' do
    it 'does zero work and spends nothing when it is off' do
      account.update!(settings: account.settings.merge('label_suggestion_mode' => 'off'))
      chat = proposable_chat(account, 'alpha')

      expect(run(chat)).to be_nil
      expect(embedding_calls).to be_empty
      expect(described_class.work_to_do?(chat)).to be(false)
    end

    it 'in "only ready" mode keeps a label that is still studying out of the proposals' do
      account.update!(settings: account.settings.merge('label_suggestion_mode' => 'ready'))

      row = run(proposable_chat(account, 'alpha'))

      expect(row).to be_unmatched
      expect(row.label_id).to be_nil
    end

    it 'in "only ready" mode proposes a label that is ready' do
      account.update!(settings: account.settings.merge('label_suggestion_mode' => 'ready'))
      allow(LabelLearning::SuggestionPayload).to receive(:ready_label_ids).and_return([label_a.id])

      expect(run(proposable_chat(account, 'alpha'))).to be_pending
    end
  end

  describe 'spending brakes' do
    it 'reserves the last daily slot before another chat starts calculating' do
      stub_const('LabelLearning::Rules::SUGGESTION_DAILY_CAP', 1)
      first = proposable_chat(account, 'alpha')
      second = proposable_chat(account, 'alpha')
      embedder = instance_double(LabelLearning::Embedder)
      allow(LabelLearning::Embedder).to receive(:new).and_return(embedder)
      calls = 0
      allow(embedder).to receive(:call) do
        calls += 1
        described_class.new(second).call if calls == 1
        fake_embedding('alpha').first(LabelLearning::Rules::DIMENSIONS)
      end

      described_class.new(first).call

      expect(LabelLearning::Suggestion.where(account: account).count).to eq(1)
      expect(calls).to eq(1)
    end

    it 'does not propose a chat labelled while the vector was being calculated' do
      chat = proposable_chat(account, 'alpha')
      embedder = instance_double(LabelLearning::Embedder)
      allow(LabelLearning::Embedder).to receive(:new).and_return(embedder)
      allow(embedder).to receive(:call) do
        Conversation.find(chat.id).update!(label_list: ['label-b'])
        fake_embedding('alpha').first(LabelLearning::Rules::DIMENSIONS)
      end

      described_class.new(chat).call

      expect(LabelLearning::Suggestion.proposed.where(conversation_id: chat.id)).not_to exist
    end

    it 'stops at the daily cap of the account' do
      stub_const('LabelLearning::Rules::SUGGESTION_DAILY_CAP', 1)
      run(proposable_chat(account, 'alpha'))
      calls = embedding_calls.size

      expect(run(proposable_chat(account, 'alpha'))).to be_nil
      expect(embedding_calls.size).to eq(calls)
    end

    it 'leaves the account alone after a provider failure' do
      LabelLearning::Eligibility.start_cooldown(account.id)

      expect(run(proposable_chat(account, 'alpha'))).to be_nil
      expect(embedding_calls).to be_empty
    end

    it 'cools down when the provider fails and logs no text' do
      allow(Captain::Llm::EmbeddingService).to receive(:new).and_raise(SocketError, 'secreto del cliente')
      allow(Rails.logger).to receive(:warn)

      expect(run(proposable_chat(account, 'alpha'))).to be_nil
      expect(LabelLearning::Eligibility.cooling_down?(account.id)).to be(true)
      expect(Rails.logger).to have_received(:warn).with(satisfy { |line| line.exclude?('secreto') })
    end

    it 'pays once when two jobs run for the same chat' do
      chat = proposable_chat(account, 'alpha')
      Redis::Alfred.set("label_suggestion:lock:#{chat.id}", '1', nx: true, ex: 60)

      expect(run(chat)).to be_nil
      expect(embedding_calls).to be_empty
    end
  end

  describe 'the second look' do
    let(:split) do
      learning_account.tap do |split_account|
        split_account.update!(settings: split_account.settings.merge('label_suggestion_mode' => 'all'))
        6.times { learn(labelled_conversation(split_account, 'alpha', ['label-a'])) }
        6.times { learn(labelled_conversation(split_account, 'alpha', ['label-b'])) }
      end
    end

    it 'looks again once, when the customer has written enough, if nothing was found' do
      chat = proposable_chat(split, 'alpha')
      first = run(chat)
      expect(first).to be_unmatched
      expect(first.incoming_count).to be < LabelLearning::Rules::SECOND_LOOK_AT
      Redis::Alfred.delete("label_suggestion:lock:#{chat.id}")
      calls = embedding_calls.size
      expect(run(chat).incoming_count).to eq(first.incoming_count)
      expect(embedding_calls.size).to eq(calls)

      3.times { chat.messages.create!(account: split, inbox: chat.inbox, message_type: :incoming, content: 'sigo hablando de alpha') }
      Redis::Alfred.delete("label_suggestion:lock:#{chat.id}")
      second = run(chat)

      expect(second.id).to eq(first.id)
      expect(second.incoming_count).to be >= LabelLearning::Rules::SECOND_LOOK_AT
      expect(embedding_calls.size).to eq(calls + 1)
    end

    it 'does not look again after a ×' do
      chat = proposable_chat(account, 'alpha')
      run(chat).dismissed!
      Redis::Alfred.delete("label_suggestion:lock:#{chat.id}")
      calls = embedding_calls.size

      expect(run(chat)).to be_dismissed
      expect(embedding_calls.size).to eq(calls)
    end
  end

  describe 'isolation between accounts' do
    it 'proposes from the examples of its own account only' do
      other = taught_account(mode: 'all')
      stranger = learning_account
      stranger.update!(settings: stranger.settings.merge('label_suggestion_mode' => 'all'))
      chat = proposable_chat(stranger, 'alpha')

      expect(other.labels.count).to eq(2)
      expect(LabelLearning::Example.where(account_id: other.id)).not_to be_empty
      expect(run(chat)).to be_unmatched
    end
  end
end
