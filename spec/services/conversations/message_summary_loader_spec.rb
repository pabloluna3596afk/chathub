require 'rails_helper'

RSpec.describe Conversations::MessageSummaryLoader do
  describe '.load' do
    let(:account) { create(:account) }
    let(:inbox) { create(:inbox, account: account, channel: create(:channel_api, account: account)) }
    let(:conversations) { create_list(:conversation, 25, account: account, inbox: inbox) }

    # The Captain participation lookup adds one message SELECT per page when batched (constant) and one per conversation
    # when loaded one by one, as the push event does.
    shared_examples 'bounded message reads' do |legacy_queries|
      it 'keeps message SELECTs constant for one and 25 conversations, including nested message payloads' do
        conversations.each { |conversation| create(:message, account: account, conversation: conversation) }
        counts = [false, true].product([1, 25]).map do |batched, size|
          rows = conversations.first(size)
          queries = []
          subscriber = lambda do |*, event|
            queries << event[:sql] if event[:sql].match?(/\ASELECT.*\bmessages\b/im)
          end
          ActiveRecord::Base.uncached do
            ActiveSupport::Notifications.subscribed(subscriber, 'sql.active_record') do
              summaries = described_class.load(rows) if batched
              rows.each do |conversation|
                locals = { conversation: conversation }
                locals[:message_summary] = summaries.fetch(conversation.id) if batched
                ApplicationController.render(partial: 'api/v1/conversations/partials/conversation', formats: [:json], locals: locals)
              end
            end
          end
          queries.size
        end

        expect(counts).to eq([legacy_queries + 1, (legacy_queries + 1) * 25, 3, 3])
      end
    end

    it_behaves_like 'bounded message reads', 5

    context 'with a channel reply window' do
      let(:inbox) do
        create(:inbox, account: account, channel: create(:channel_api, account: account, additional_attributes: { agent_reply_time_window: '12' }))
      end

      it_behaves_like 'bounded message reads', 6
    end

    it 'returns exactly the legacy JSON for empty, activity-only, unread, attached and tied seed messages' do
      rows = create_list(:conversation, 5, account: account, inbox: inbox)
      create(:message, conversation: rows[1], account: account, message_type: :activity)
      rows[2].update!(agent_last_seen_at: 1.hour.ago)
      create(:message, conversation: rows[2], account: account, created_at: 2.hours.ago)
      12.times do |index|
        create(:message, conversation: rows[2], account: account, created_at: 30.minutes.ago + index.seconds, private: index.even?)
      end
      create(:message, :with_attachment, conversation: rows[3], account: account)
      rows[3].contact.update_labels(%w[vip support])
      tied = Time.current.change(usec: 0)
      create(:message, conversation: rows[4], account: account, created_at: tied, message_type: :activity)
      seed = create(:message, conversation: rows[4], account: account, created_at: tied, content_type: :input_csat)
      # A mismatched tenant row must never become the seed, non-activity message or unread count.
      foreign = create(:message, conversation: rows[4], account: account)
      foreign.update_columns(account_id: create(:account).id, created_at: 1.minute.from_now) # rubocop:disable Rails/SkipsModelValidations
      summaries = described_class.load(rows)

      rows.each do |conversation|
        legacy = ApplicationController.render(partial: 'api/v1/conversations/partials/conversation', formats: [:json],
                                              locals: { conversation: conversation })
        batched = ApplicationController.render(partial: 'api/v1/conversations/partials/conversation', formats: [:json],
                                               locals: { conversation: conversation, message_summary: summaries.fetch(conversation.id) })
        expect(JSON.parse(batched)).to eq(JSON.parse(legacy))
      end
      expect(summaries.fetch(rows[0].id)[:messages]).to eq([])
      expect(summaries.fetch(rows[1].id)[:last_non_activity_message]).to be_nil
      expect(summaries.fetch(rows[2].id)[:unread_count]).to eq(10)
      expect(summaries.fetch(rows[4].id)[:messages].sole[:id]).to eq(seed.id)
    end
  end

  context 'with instance loading' do
    let(:account) { create(:account) }
    let(:inbox) { create(:inbox, account: account) }
    let(:agent) { create(:user, account: account) }
    let(:agent_bot) { create(:agent_bot, account: account) }

    def create_conversation(agent_last_seen_at: 1.hour.ago)
      create(:conversation, account: account, inbox: inbox, agent_last_seen_at: agent_last_seen_at)
    end

    def create_message(conversation, message_type, created_at: Time.current, sender: conversation.contact)
      create(:message, account: account, inbox: inbox, conversation: conversation, message_type: message_type, created_at: created_at, sender: sender)
    end

    def attach_image(message)
      attachment = message.attachments.new(account_id: account.id, file_type: :image)
      attachment.file.attach(io: Rails.root.join('spec/assets/avatar.png').open, filename: 'avatar.png', content_type: 'image/png')
      attachment.save!
    end

    def queries(&)
      statements = []
      callback = ->(_name, _start, _finish, _id, payload) { statements << payload[:sql] unless payload[:name] == 'SCHEMA' }
      ActiveSupport::Notifications.subscribed(callback, 'sql.active_record', &)
      statements
    end

    def summary_values(summary)
      [summary.last_message, summary.last_non_activity_message, summary.unread_count]
    end

    describe '#perform' do
      let(:without_messages) { create_conversation }
      let(:activity_only) { create_conversation }
      let(:trailing_activities) { create_conversation }
      let(:never_seen) { create_conversation(agent_last_seen_at: nil) }
      let(:many_unread) { create_conversation }
      let(:same_second) { create_conversation }
      let!(:conversations) { [without_messages, activity_only, trailing_activities, never_seen, many_unread, same_second] }

      before do
        create_message(activity_only, :activity, sender: nil)

        create_message(trailing_activities, :incoming, created_at: 2.hours.ago)
        attach_image(create_message(trailing_activities, :outgoing, created_at: 3.minutes.ago, sender: agent))
        create_message(trailing_activities, :activity, created_at: 2.minutes.ago, sender: nil)
        create_message(trailing_activities, :activity, created_at: 1.minute.ago, sender: nil)

        create_message(never_seen, :incoming, created_at: 2.days.ago)
        create_message(never_seen, :incoming, created_at: 1.minute.ago)

        12.times { |index| create_message(many_unread, :incoming, created_at: (12 - index).minutes.ago) }
        attach_image(create_message(many_unread, :outgoing, sender: agent_bot))

        created_at = 1.minute.ago
        create_message(same_second, :activity, created_at: created_at, sender: nil)
        create_message(same_second, :template, created_at: created_at, sender: nil)
      end

      it 'loads the same summary that each conversation loads for itself' do
        expected = conversations.map { |conversation| summary_values(Conversations::MessageSummary.new(conversation)) }

        described_class.new(conversations).perform

        expect(conversations.map { |conversation| summary_values(conversation.message_summary) }).to eq(expected)
        expect(conversations.map { |conversation| conversation.message_summary.unread_count }).to eq([0, 0, 0, 2, 10, 0])
      end

      it 'reads the messages table twice for any number of conversations' do
        statements = queries { described_class.new(conversations).perform }

        expect(statements.count { |sql| sql.include?('FROM "messages"') }).to eq(2)
      end

      it 'leaves nothing to query when the summaries are serialized' do
        # A user sender reads its account user for the current account
        Current.account = account
        loaded = Conversation.where(id: conversations.map(&:id)).includes(:contact_inbox).to_a
        described_class.new(loaded).perform

        statements = queries do
          loaded.each do |conversation|
            summary = conversation.message_summary
            summary.last_message&.push_event_data
            summary.last_non_activity_message&.push_event_data
          end
        end

        expect(statements).to be_empty
      end

      it 'does not query for an empty list' do
        expect(queries { expect(described_class.new([]).perform).to eq([]) }).to be_empty
      end
    end
  end
end
