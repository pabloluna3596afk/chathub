message_summaries = Conversations::MessageSummaryLoader.load(@conversations)
@contact_labels_by_id = Contacts::LabelsPreloader.call(account: Current.account, contact_ids: @conversations.map(&:contact_id))

json.payload do
  json.array! @conversations do |conversation|
    json.partial! 'api/v1/conversations/partials/conversation',
                  formats: [:json],
                  conversation: conversation, message_summary: message_summaries.fetch(conversation.id)
  end
end
