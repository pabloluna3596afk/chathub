require 'rails_helper'

RSpec.describe Messages::DeferredOutboundJob do
  let(:account) { create(:account) }
  let(:conversation) { create(:conversation, account: account) }
  let(:rule) { create(:automation_rule, account: account) }
  let(:job) do
    described_class.new(conversation_id: conversation.id, content: 'Deferred reply',
                        message_source_attrs: MessageSourceAttributes.for_automation(rule))
  end

  it 'does not duplicate a message when the same queued job is delivered again' do
    payload = job.serialize

    2.times { described_class.execute(payload) }

    expect(conversation.messages.outgoing.where(content: 'Deferred reply').count).to eq(1)
  end

  it 'can send the same content from two separately scheduled jobs' do
    2.times do
      described_class.perform_now(conversation_id: conversation.id, content: 'Deferred reply',
                                  message_source_attrs: MessageSourceAttributes.for_automation(rule))
    end

    expect(conversation.messages.outgoing.where(content: 'Deferred reply').count).to eq(2)
  end

  it 'does not duplicate an attachment when the same queued job is delivered again' do
    blob = get_blob_for(Rails.root.join('spec/assets/avatar.png'), 'image/png')
    attachment_job = described_class.new(conversation_id: conversation.id, blob_ids: [blob.id],
                                         message_source_attrs: MessageSourceAttributes.for_automation(rule))
    payload = attachment_job.serialize

    2.times { described_class.execute(payload) }

    message = conversation.messages.outgoing.sole
    expect(message.attachments.sole.file.blob).to eq(blob)
    expect(message.content_attributes['automation_rule_id']).to eq(rule.id)
  end

  it 'can retry when message creation failed before committing' do
    builder = instance_double(Messages::MessageBuilder)
    allow(Messages::MessageBuilder).to receive(:new).and_return(builder)
    allow(builder).to receive(:perform).and_raise(ActiveRecord::RecordInvalid)

    expect { job.perform_now }.to(raise_error { |error| expect(error.class.name).to eq('ActiveRecord::RecordInvalid') })
    expect(conversation.messages.outgoing).to be_empty

    allow(Messages::MessageBuilder).to receive(:new).and_call_original
    job.perform_now

    expect(conversation.messages.outgoing.where(content: 'Deferred reply').count).to eq(1)
  end

  context 'when a user scheduled the message' do
    let(:user) { create(:user, account: account, role: :agent) }
    let(:macro) { create(:macro, account: account, created_by: user) }
    let(:payload) do
      described_class.new(conversation_id: conversation.id, content: 'Scheduled by an agent', user_id: user.id,
                          message_source_attrs: MessageSourceAttributes.for_macro(macro)).serialize
    end

    before { create(:inbox_member, user: user, inbox: conversation.inbox) }

    it 'keeps the author when access is still allowed' do
      described_class.execute(payload)

      expect(conversation.messages.outgoing.sole.sender).to eq(user)
    end

    it 'does not send after account membership is removed' do
      queued_payload = payload
      account.account_users.find_by!(user: user).destroy!

      expect { described_class.execute(queued_payload) }.not_to change(Message, :count)
    end

    it 'does not send an attachment after inbox access is removed' do
      blob = get_blob_for(Rails.root.join('spec/assets/avatar.png'), 'image/png')
      queued_payload = described_class.new(conversation_id: conversation.id, blob_ids: [blob.id], user_id: user.id,
                                           message_source_attrs: MessageSourceAttributes.for_macro(macro)).serialize
      conversation.inbox.inbox_members.find_by!(user: user).destroy!

      expect { described_class.execute(queued_payload) }.not_to change(Message, :count)
    end

    it 'does not turn a deleted author into a system sender' do
      queued_payload = payload
      user.destroy!

      expect { described_class.execute(queued_payload) }.not_to change(Message, :count)
    end

    it 'allows an administrator without inbox membership' do
      queued_payload = payload
      account.account_users.find_by!(user: user).update!(role: :administrator)
      conversation.inbox.inbox_members.find_by!(user: user).destroy!

      described_class.execute(queued_payload)

      expect(conversation.messages.outgoing.sole.sender).to eq(user)
    end

    it 'allows a team member without inbox membership' do
      queued_payload = payload
      team = create(:team, account: account)
      create(:team_member, team: team, user: user)
      conversation.update!(team: team)
      conversation.inbox.inbox_members.find_by!(user: user).destroy!

      described_class.execute(queued_payload)

      expect(conversation.messages.outgoing.sole.sender).to eq(user)
    end
  end
end
