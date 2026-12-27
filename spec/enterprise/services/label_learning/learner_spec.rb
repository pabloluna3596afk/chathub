require 'rails_helper'

RSpec.describe LabelLearning::Learner do
  let(:account) { learning_account }
  let(:label_a) { account.labels.find_by(title: 'label-a') }
  let(:label_b) { account.labels.find_by(title: 'label-b') }
  let!(:embedding_calls) { stub_embeddings }

  before do
    allow(Llm::Config).to receive(:api_key_configured?).and_return(true)
    Redis::Alfred.delete("label_learning:cooldown:#{account.id}")
  end

  def teach(times, topic:, label:, in_account: account)
    Array.new(times) { learn(labelled_conversation(in_account, topic, [label])) }
  end

  describe 'order of the steps' do
    it 'includes inherited contact labels when a person later labels the conversation' do
      conversation = labelled_conversation(account, 'alpha', [])
      conversation.contact.update!(label_list: ['label-a'])
      Conversations::InheritContactLabelsService.new(conversation: conversation).perform
      conversation = Conversation.find(conversation.id)
      Current.user = create(:user, account: account, role: :agent)

      expect { conversation.add_labels(['label-b']) }.to have_enqueued_job(LabelLearning::LearnJob).with(conversation.id)

      expect(learn(conversation).label_ids).to contain_exactly(label_a.id, label_b.id)
    ensure
      Current.reset
    end

    it 'learns the first chats without proposing or counting anything' do
      example = learn(labelled_conversation(account, 'alpha', ['label-a']))

      expect(example.learned_at).to be_present
      expect(example.label_ids).to eq([label_a.id])
      expect(example.predicted_label_id).to be_nil
      expect(example.prediction_hit).to be_nil
    end

    it 'guesses with earlier examples only, before the chat has its own labels stored' do
      teach(12, topic: 'alpha', label: 'label-a')
      conversation = labelled_conversation(account, 'alpha', ['label-a'])
      seen = nil
      allow(LabelLearning::Predictor).to receive(:new).and_wrap_original do |original, **args|
        real = original.call(**args)
        spy = instance_double(LabelLearning::Predictor)
        allow(spy).to receive(:call) do |vector, **kwargs|
          row = LabelLearning::Example.find(kwargs[:exclude_id])
          seen = { labels: row.label_ids, learned_at: row.learned_at }
          real.call(vector, **kwargs)
        end
        spy
      end

      example = learn(conversation)

      expect(seen).to eq(labels: [], learned_at: nil)
      expect(example.predicted_label_id).to eq(label_a.id)
      expect(example.prediction_hit).to be(true)
      expect(example.predicted_confidence).to be >= LabelLearning::Rules::MIN_CONFIDENCE
    end

    it 'cannot copy its own answer: the only example in the account gives no proposal' do
      example = learn(labelled_conversation(account, 'alpha', ['label-a']))

      expect(example.predicted_label_id).to be_nil
    end

    it 'records a miss when the team chose a different label' do
      teach(12, topic: 'alpha', label: 'label-a')

      example = learn(labelled_conversation(account, 'alpha', ['label-b']))

      expect(example.predicted_label_id).to eq(label_a.id)
      expect(example.prediction_hit).to be(false)
    end

    it 'counts a hit when the proposed label is any of the several the team chose' do
      teach(12, topic: 'alpha', label: 'label-a')

      example = learn(labelled_conversation(account, 'alpha', %w[label-a label-b]))

      expect(example.prediction_hit).to be(true)
      expect(example.label_ids).to contain_exactly(label_a.id, label_b.id)
    end

    it 'makes no proposal when the neighbours disagree' do
      teach(6, topic: 'alpha', label: 'label-a')
      teach(6, topic: 'alpha', label: 'label-b')

      example = learn(labelled_conversation(account, 'alpha', ['label-a']))

      expect(example.predicted_label_id).to be_nil
    end

    it 'does not store the text of the chat anywhere' do
      example = learn(labelled_conversation(account, 'alpha', ['label-a']))

      expect(LabelLearning::Example.column_names).not_to include('content', 'text', 'body')
      expect(example.attributes.values.map(&:to_s).join).not_to include('hola alpha')
    end
  end

  describe 'one chat, one attempt' do
    it 'does not pay for the vector or count a second attempt when learned again' do
      teach(12, topic: 'alpha', label: 'label-a')
      conversation = labelled_conversation(account, 'alpha', ['label-a'])
      learn(conversation)
      calls_before = embedding_calls.size
      attempts_before = LabelLearning::StatsService.new(account).call[:overall_attempts]

      3.times { learn(conversation) }

      expect(embedding_calls.size).to eq(calls_before)
      expect(LabelLearning::Example.where(conversation_id: conversation.id).count).to eq(1)
      expect(LabelLearning::StatsService.new(account).call[:overall_attempts]).to eq(attempts_before)
    end

    it 'judges the stored attempt again when the team changes the labels, without a new attempt' do
      teach(12, topic: 'alpha', label: 'label-a')
      conversation = labelled_conversation(account, 'alpha', ['label-a'])
      example = learn(conversation)
      expect(example.prediction_hit).to be(true)
      attempts_before = LabelLearning::StatsService.new(account).call[:overall_attempts]

      conversation.update!(label_list: ['label-b'])
      example = learn(conversation)
      expect(example.label_ids).to eq([label_b.id])
      expect(example.prediction_hit).to be(false)

      conversation.update!(label_list: ['label-a'])
      expect(learn(conversation).prediction_hit).to be(true)
      expect(LabelLearning::StatsService.new(account).call[:overall_attempts]).to eq(attempts_before)
    end

    it 'stops teaching and counting when every label is removed, and resumes when one returns' do
      teach(12, topic: 'alpha', label: 'label-a')
      conversation = labelled_conversation(account, 'alpha', ['label-a'])
      learn(conversation)
      attempts_before = LabelLearning::StatsService.new(account).call[:overall_attempts]

      conversation.update!(label_list: [])
      example = learn(conversation)
      expect(example.label_ids).to be_empty
      expect(example.prediction_hit).to be_nil
      expect(LabelLearning::Example.usable.where(id: example.id)).to be_empty
      expect(LabelLearning::StatsService.new(account).call[:overall_attempts]).to eq(attempts_before - 1)

      conversation.update!(label_list: ['label-a'])
      expect(learn(conversation).prediction_hit).to be(true)
      expect(embedding_calls.size).to eq(13)
    end

    it 'ignores a chat that is not labelled yet' do
      expect(learn(labelled_conversation(account, 'alpha', []))).to be_nil
      expect(embedding_calls).to be_empty
    end
  end

  describe 'what is sent to the provider' do
    it 'reads only public customer messages, at most 12 and 1,500 characters' do
      extra = [{ message_type: :outgoing, content: 'respuesta del equipo' }, { message_type: :outgoing, private: true, content: 'nota privada' },
               { message_type: :incoming, private: true, content: 'nota entrante privada' }]
      extra += Array.new(14) { |i| { message_type: :incoming, content: "mensaje #{i} #{'x' * 300}" } }

      learn(labelled_conversation(account, 'alpha', ['label-a'], extra_messages: extra))

      text = embedding_calls.last
      expect(text).not_to include('respuesta del equipo', 'nota privada', 'nota entrante privada')
      expect(text.length).to be <= LabelLearning::Rules::MAX_TEXT_CHARS
      expect(text.lines.size).to be <= LabelLearning::Rules::MAX_MESSAGES
    end

    it 'skips chats with almost no customer text' do
      conversation = labelled_conversation(account, 'a', ['label-a'])
      conversation.messages.update_all(content: 'hi') # rubocop:disable Rails/SkipsModelValidations

      expect(learn(conversation)).to be_nil
      expect(embedding_calls).to be_empty
    end

    it 'keeps the vector at 256 numbers of length one' do
      example = learn(labelled_conversation(account, 'alpha', ['label-a']))

      expect(example.embedding.size).to eq(256)
      expect(Math.sqrt(example.embedding.sum { |value| value * value })).to be_within(1e-4).of(1.0)
    end
  end

  describe 'accounts' do
    it 'never learns when Captain is off, a key is missing or there is a single label' do
      off = learning_account(captain: false)
      one = learning_account(labels: ['solo'])
      expect(learn(labelled_conversation(off, 'alpha', ['label-a']))).to be_nil
      expect(learn(labelled_conversation(one, 'alpha', ['solo']))).to be_nil
      allow(Llm::Config).to receive(:api_key_configured?).and_return(false)
      expect(learn(labelled_conversation(account, 'alpha', ['label-a']))).to be_nil
      expect(embedding_calls).to be_empty
    end

    it 'keeps accounts apart: one account never proposes from another account\'s examples nor shares its score' do
      other = learning_account
      other_label = other.labels.find_by(title: 'label-a')
      teach(12, topic: 'alpha', label: 'label-a', in_account: other)

      mine = learn(labelled_conversation(account, 'alpha', ['label-a']))

      expect(mine.predicted_label_id).to be_nil
      expect(LabelLearning::StatsService.new(account).call[:learned_conversations]).to eq(1)
      other_stats = LabelLearning::StatsService.new(other).call
      expect(other_stats[:learned_conversations]).to eq(12)
      expect(other_stats[:labels].find { |row| row[:label_id] == other_label.id }[:examples]).to eq(12)
      expect(LabelLearning::StatsService.new(account).call[:labels].sum { |row| row[:examples] }).to eq(1)
    end

    it 'keeps accounts apart in the predictor even with the same vectors' do
      other = learning_account
      teach(12, topic: 'alpha', label: 'label-a', in_account: other)
      vector = LabelLearning::Embedder.new(account.id).call('alpha')

      result = LabelLearning::Predictor.new(account_id: account.id, valid_label_ids: account.labels.pluck(:id)).call(vector)

      expect(result).to be_nil
    end
  end

  describe 'spending brakes' do
    it 'stops embedding after the daily cap and does not queue the rest' do
      stub_const('LabelLearning::Rules::DAILY_CHAT_CAP', 3)

      examples = Array.new(5) { learn(labelled_conversation(account, 'alpha', ['label-a'])) }

      expect(examples.compact.size).to eq(3)
      expect(embedding_calls.size).to eq(3)
    end

    it 'counts the cap per account' do
      stub_const('LabelLearning::Rules::DAILY_CHAT_CAP', 2)
      other = learning_account
      Array.new(2) { learn(labelled_conversation(other, 'alpha', ['label-a'])) }

      expect(learn(labelled_conversation(account, 'alpha', ['label-a']))).to be_present
    end

    it 'does not charge the customer\'s plan: the embedding is recorded with zero units' do
      learn(labelled_conversation(account, 'alpha', ['label-a']))

      expect(Llm::UnitCosts.fetch(:embedding)).to eq(0)
    end
  end

  describe 'when the provider fails' do
    before do
      failing = instance_double(Captain::Llm::EmbeddingService)
      allow(failing).to receive(:get_embedding).and_raise(Captain::Llm::EmbeddingService::EmbeddingsError, 'texto secreto')
      allow(Captain::Llm::EmbeddingService).to receive(:new).and_return(failing)
    end

    it 'leaves no row, does not raise, and waits before trying again' do
      conversation = labelled_conversation(account, 'alpha', ['label-a'])

      expect { learn(conversation) }.not_to raise_error
      expect(LabelLearning::Example.count).to eq(0)
      expect(LabelLearning::Eligibility.cooling_down?(account.id)).to be(true)

      expect(Captain::Llm::EmbeddingService).not_to receive(:new)
      expect(learn(conversation)).to be_nil
    end

    it 'does not write the error message or the text to the log' do
      allow(Rails.logger).to receive(:warn)
      learn(labelled_conversation(account, 'alpha', ['label-a']))

      expect(Rails.logger).to have_received(:warn).with(
        satisfy { |line| line.include?('EmbeddingsError') && line.exclude?('texto secreto') && line.exclude?('alpha') }
      )
    end

    it 'never raises from the job, so the queue does not retry it' do
      conversation = labelled_conversation(account, 'alpha', ['label-a'])

      expect { LabelLearning::LearnJob.perform_now(conversation.id) }.not_to raise_error
    end
  end

  describe 'labels renamed or deleted' do
    it 'keeps the learning of a renamed label and shows the new name' do
      teach(12, topic: 'alpha', label: 'label-a')
      label_a.update!(title: 'nuevo-nombre')

      row = LabelLearning::StatsService.new(account).call[:labels].find { |entry| entry[:label_id] == label_a.id }

      expect(row[:title]).to eq('nuevo-nombre')
      expect(row[:examples]).to eq(12)
    end

    it 'forgets a deleted label everywhere and does not propose it' do
      label_c = create(:label, account: account, title: 'label-c')
      teach(12, topic: 'alpha', label: 'label-a')
      label_a.destroy!

      expect(LabelLearning::StatsService.new(account).call[:labels].map { |row| row[:label_id] }).to contain_exactly(label_b.id, label_c.id)
      vector = LabelLearning::Embedder.new(account.id).call('alpha')
      result = LabelLearning::Predictor.new(account_id: account.id, valid_label_ids: [label_b.id, label_c.id]).call(vector)
      expect(result).to be_nil

      Redis::Alfred.delete(LabelLearning::Cleanup.key(account.id))
      learn(labelled_conversation(account, 'beta', ['label-b']))
      expect(LabelLearning::Example.where(account_id: account.id).pluck(:label_ids).flatten.uniq).to eq([label_b.id])
    end
  end

  describe 'cleanup with the records' do
    it 'removes the example with its conversation and has cascade keys for conversation and account' do
      conversation = labelled_conversation(account, 'alpha', ['label-a'])
      learn(conversation)

      conversation.destroy!

      expect(LabelLearning::Example.count).to eq(0)
      keys = ActiveRecord::Base.connection.foreign_keys(:label_learning_examples).to_h { |fk| [fk.to_table, fk.on_delete] }
      expect(keys).to eq('accounts' => :cascade, 'conversations' => :cascade)
    end
  end

  describe 'when a proposal was shown in the chat' do
    let(:chat) { labelled_conversation(account, 'alpha', nil) }

    before { teach(12, topic: 'alpha', label: 'label-a') }

    def propose(conversation)
      LabelLearning::Suggestion.create!(account: account, conversation: conversation, label_id: label_a.id, confidence: 0.9,
                                        status: :pending, calculated_at: Time.current)
    end

    it 'learns the labels of the chat but does not count it in the hit rate (✓ would only measure trust)' do
      propose(chat)
      chat.update!(label_list: ['label-a'])

      example = learn(chat)

      expect(example.label_ids).to eq([label_a.id])
      expect(example.learned_at).to be_present
      expect(example.predicted_label_id).to be_nil
      expect(example.prediction_hit).to be_nil
    end

    it 'does not count a × either, nor a different label chosen after seeing the proposal' do
      propose(chat).dismissed!
      chat.update!(label_list: ['label-b'])

      example = learn(chat)

      expect(example.label_ids).to eq([label_b.id])
      expect(example.prediction_hit).to be_nil
    end

    it 'keeps counting the chats where nothing was shown (a look that found nothing, or the blind holdout)' do
      LabelLearning::Suggestion.create!(account: account, conversation: chat, status: :unmatched, calculated_at: Time.current)
      chat.update!(label_list: ['label-a'])

      example = learn(chat)

      expect(example.predicted_label_id).to eq(label_a.id)
      expect(example.prediction_hit).to be(true)
    end

    it 'does not move the stats of the label with the chats that were influenced' do
      before_stats = LabelLearning::StatsService.new(account).call[:overall_attempts]
      propose(chat)
      chat.update!(label_list: ['label-a'])
      learn(chat)

      expect(LabelLearning::StatsService.new(account).call[:overall_attempts]).to eq(before_stats)
    end

    it 'stops counting an earlier blind attempt if a proposal is shown before relabelling' do
      chat.update!(label_list: ['label-a'])
      example = learn(chat)
      expect(example.predicted_label_id).to eq(label_a.id)
      expect(example.prediction_hit).to be(true)

      chat.update!(label_list: [])
      propose(chat)
      chat.update!(label_list: ['label-b'])
      learn(chat)

      expect(example.reload.predicted_label_id).to be_nil
      expect(example.predicted_confidence).to be_nil
      expect(example.prediction_hit).to be_nil
      expect(example.label_ids).to eq([label_b.id])
    end
  end
end
