require 'rails_helper'

RSpec.describe LabelLearning::ConversationHook do
  let(:account) { learning_account }
  let(:agent) { create(:user, account: account, role: :agent) }
  # A fresh instance, as in a later request: the object that created a conversation ignores its first label changes.
  let(:conversation) { Conversation.find(labelled_conversation(account, 'alpha', []).id) }

  after { Current.reset }

  it 'queues learning when a person labels a conversation' do
    Current.user = agent

    expect { conversation.update!(label_list: ['label-a']) }.to have_enqueued_job(LabelLearning::LearnJob).with(conversation.id).on_queue('low')
  end

  it 'queues it again when the person changes the labels' do
    Current.user = agent
    conversation.update!(label_list: ['label-a'])

    expect { conversation.update!(label_list: ['label-b']) }.to have_enqueued_job(LabelLearning::LearnJob)
  end

  it 'does not queue for changes that are not labels' do
    Current.user = agent

    expect { conversation.update!(priority: :high) }.not_to have_enqueued_job(LabelLearning::LearnJob)
  end

  it 'does not take labels set without a person (Captain, auto-resolve, bots, widget)' do
    Current.user = nil

    expect { conversation.add_labels('label-a') }.not_to have_enqueued_job(LabelLearning::LearnJob)
  end

  it 'does not take labels put by an automation rule, a macro or an assignment rule, even from a signed-in person' do
    Current.user = agent
    [create(:automation_rule, account: account), create(:macro, account: account)].each do |executor|
      Current.executed_by = executor
      expect { conversation.update!(label_list: ['label-a']) }.not_to have_enqueued_job(LabelLearning::LearnJob)
      conversation.update!(label_list: [])
    end
  end

  it 'does not copy or learn the contact labels when creating a conversation' do
    Current.user = agent
    contact = create(:contact, account: account)
    contact.update!(label_list: ['label-a'])
    inbox = create(:inbox, account: account, channel: create(:channel_widget, account: account))
    contact_inbox = create(:contact_inbox, contact: contact, inbox: inbox)

    expect do
      fresh = create(:conversation, account: account, inbox: inbox, contact: contact, contact_inbox: contact_inbox)
      expect(fresh.reload.label_list).to be_empty
    end.not_to have_enqueued_job(LabelLearning::LearnJob)
  end

  it 'does not queue for accounts without Captain' do
    plain = learning_account(captain: false)
    Current.user = create(:user, account: plain, role: :agent)

    fresh = Conversation.find(labelled_conversation(plain, 'alpha', []).id)

    expect { fresh.update!(label_list: ['label-a']) }.not_to have_enqueued_job(LabelLearning::LearnJob)
  end

  it 'never breaks the labelling if queueing fails' do
    Current.user = agent
    allow(LabelLearning::LearnJob).to receive(:perform_later).and_raise(StandardError, 'redis down')

    expect { conversation.update!(label_list: ['label-a']) }.not_to raise_error
    expect(conversation.reload.label_list).to eq(['label-a'])
  end
end
