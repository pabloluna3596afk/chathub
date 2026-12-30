class Api::V1::Accounts::Contacts::ConversationContextController < Api::V1::Accounts::Contacts::BaseController
  private

  def ensure_contact
    conversations = Conversations::PermissionFilterService.new(Current.account.conversations, Current.user, Current.account).perform
    context_contacts = Current.account.contacts.where(id: conversations.select(:contact_id))
    @contact = visible_contacts.or(context_contacts).find(params[:contact_id])
  end
end
