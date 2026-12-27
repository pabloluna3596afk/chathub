require 'rails_helper'

RSpec.describe AutomationRuleListener do
  let(:listener) { described_class.instance }
  let(:account) { create(:account) }
  let(:contact) { create(:contact, account: account) }
  let(:conversation) { create(:conversation, account: account, contact: contact) }
  let(:conditions) { [{ attribute_key: 'contact_labels', filter_operator: 'equal_to', values: ['vip'], query_operator: nil }] }

  marking_times = [true, false]
  %w[conversation_created message_created conversation_updated conversation_resolved].each do |event_name|
    marking_times.each do |marked_before_chat|
      it "runs #{event_name} with the contact marked #{marked_before_chat ? 'before' : 'after'} creating the chat" do
        contact.update!(label_list: ['vip']) if marked_before_chat
        conversation.contact.labels.load
        contact.update!(label_list: ['vip']) unless marked_before_chat
        create(:automation_rule, account: account, event_name: event_name, conditions: conditions,
                                 actions: [{ action_name: 'add_label', action_params: ['processed'] }])
        message = create(:message, conversation: conversation, account: account, inbox: conversation.inbox, message_type: :incoming)
        event = Events::Base.new(event_name, Time.current, conversation: conversation, message: message)

        listener.public_send(event_name, event)

        expect(conversation.reload.label_list).to contain_exactly('processed')
        expect(contact.reload.label_list).to contain_exactly('vip')
      end
    end
  end

  it 'keeps automation-originated label and message events from running other matching rules' do
    contact.update!(label_list: ['vip'])
    rule = create(:automation_rule, account: account, event_name: 'conversation_updated', conditions: conditions,
                                    actions: [{ action_name: 'add_label', action_params: ['processed'] }])
    create(:automation_rule, account: account, event_name: 'message_created', conditions: conditions,
                             actions: [{ action_name: 'add_label', action_params: ['again'] }])
    message = create(:message, conversation: conversation, account: account, inbox: conversation.inbox,
                               content_attributes: { automation_rule_id: rule.id }, message_type: :outgoing)
    expect(AutomationRules::ActionService).not_to receive(:new)

    event = Events::Base.new('conversation_updated', Time.current, conversation: conversation, performed_by: rule)
    listener.conversation_updated(event)
    listener.message_created(Events::Base.new('message_created', Time.current, message: message))
    expect(conversation.reload.label_list).to be_empty
  end
end
