message_summaries = Conversations::MessageSummaryLoader.load(@conversations)
@contact_labels_by_id = Contacts::LabelsPreloader.call(account: Current.account, contact_ids: @conversations.map(&:contact_id))

json.meta do
  json.mine_count @conversations_count[:mine_count]
  json.unassigned_count @conversations_count[:unassigned_count]
  json.all_count @conversations_count[:all_count]
end
json.payload do
  json.array! @conversations do |conversation|
    json.partial! 'api/v1/conversations/partials/conversation',
                  formats: [:json],
                  conversation: conversation, message_summary: message_summaries.fetch(conversation.id)
  end
end
