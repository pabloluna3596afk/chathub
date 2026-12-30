require 'rails_helper'

RSpec.describe OpportunityListener do
  let(:account) { create(:account) }
  let(:conversation) { create(:conversation, account: account) }
  let(:agent) { create(:user, account: account).tap { |user| create(:inbox_member, user: user, inbox: conversation.inbox) } }
  let(:outsider) { create(:user, account: account) }
  let(:message) { build(:message, account: account, conversation: conversation, inbox: conversation.inbox, message_type: :activity) }

  before do
    account.enable_features!('sales_pipeline')
    create(:opportunity, account: account, conversation: conversation, contact: conversation.contact,
                         pipeline_stage: create(:pipeline_stage, account: account))
    clear_enqueued_jobs
  end

  def message_created
    described_class.instance.message_created(Events::Base.new(Events::Types::MESSAGE_CREATED, Time.current, message: message))
  end

  def count_queries(&)
    total = 0
    counter = ->(*, payload) { total += 1 unless payload[:name].to_s.match?(/SCHEMA|TRANSACTION/) }
    ActiveSupport::Notifications.subscribed(counter, 'sql.active_record', &)
    total
  end

  it 'tells the audience once that the sales of the conversation moved, without their data' do
    [agent, outsider]
    sent = []
    allow(ActionCable.server).to receive(:broadcast) { |token, payload| sent << [token, payload] }

    perform_enqueued_jobs(only: Opportunities::ConversationChangedJob) { message_created }

    expect(sent).to eq([[agent.pubsub_token, { event: 'opportunity.invalidated',
                                               data: { account_id: account.id, conversation_id: conversation.id, access_changed: false } }]])
  end

  it 'costs the same with a long history of closed sales' do
    agent
    message_created
    perform_enqueued_jobs(only: Opportunities::ConversationChangedJob)
    single = count_queries { perform_enqueued_jobs(only: Opportunities::ConversationChangedJob) { message_created } }
    won = create(:pipeline_stage, :won, account: account)
    create_list(:opportunity, 6, account: account, conversation: conversation, contact: conversation.contact,
                                 pipeline_stage: won, status: 'won', closed_at: 1.year.ago)

    clear_enqueued_jobs
    expect(count_queries { perform_enqueued_jobs(only: Opportunities::ConversationChangedJob) { message_created } }).to be <= single
  end

  it 'sends nothing for a conversation without sales' do
    Opportunity.delete_all
    expect { message_created }.not_to have_enqueued_job(Opportunities::ConversationChangedJob)
  end

  it 'tells everyone when the owner, team or participants change, because whoever lost access must drop the sale' do
    event = Events::Base.new('assignee.changed', Time.current, conversation: conversation)
    changed = have_enqueued_job(Opportunities::ConversationChangedJob).with(conversation.id, access_changed: true)

    expect { described_class.instance.assignee_changed(event) }.to changed
    expect { described_class.instance.team_changed(event) }.to changed
    participant = create(:conversation_participant, account: account, conversation: conversation, user: agent)
    expect { participant.destroy! }.to changed
  end

  it 'names the conversation only to whoever can see it' do
    [agent, outsider]
    sent = {}
    allow(ActionCable.server).to receive(:broadcast) { |token, payload| sent[token] = payload[:data] }

    Opportunities::ConversationChangedJob.perform_now(conversation.id, access_changed: true)

    expect(sent).to eq(agent.pubsub_token => { account_id: account.id, conversation_id: conversation.id, access_changed: true },
                       outsider.pubsub_token => { account_id: account.id, access_changed: true })
  end

  it 'asks a person to check again when their role changes' do
    membership = agent.account_users.find_by!(account: account)

    expect { membership.update!(role: :administrator) }
      .to have_enqueued_job(ActionCableBroadcastJob).with([agent.pubsub_token], 'opportunity.invalidated',
                                                          { account_id: account.id, access_changed: true })
  end
end
