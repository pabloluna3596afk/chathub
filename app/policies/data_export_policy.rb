class DataExportPolicy < ApplicationPolicy
  def index?
    contacts? || conversations?
  end

  def create?
    contacts?
  end

  def show?
    return false unless record.account_id == account.id && record.initiated_by_id == user.id
    return false unless record.export_options.fetch('required_features', []).all? { |feature| account.feature_enabled?(feature) }

    record.data_type == 'conversations' ? conversations? : contact_export_available?
  end

  def conversations?
    permitted_download? && ConversationPolicy.new(user_context, Conversation).export?
  end

  def preview?
    conversations?
  end

  def retry?
    show?
  end

  def download?
    show?
  end

  def rerun?
    show?
  end

  class Scope < Scope
    def resolve
      policy = DataExportPolicy.new(user_context, DataExport)
      types = []
      types << 'contacts' if policy.create?
      types << 'conversations' if policy.conversations?
      scope.where(account_id: account.id, initiated_by_id: user.id, data_type: types)
    end
  end

  private

  def contacts?
    permitted_download? && ContactPolicy.new(user_context, Contact).export?
  end

  def contact_export_available?
    return false unless contacts?

    Contacts::OwnerFeatureGate.validate_surface!(account, columns: record.export_options['column_names'], payload: record.export_options['payload'])
    signature = record.export_options['contact_visibility_signature']
    access = Contacts::PermissionFilterService.new(account.contacts, user, account, membership: account_user)
    return access.visibility == 'all' if signature.blank?

    selection = DataExports::ContactSelection.new(account: account, user: user, options: record.export_options)
    signature == selection.visibility_signature
  rescue CustomExceptions::ContactOwner
    false
  end

  def permitted_download?
    account_user.present? && account_user.user_id == user.id && account_user.account_id == account.id &&
      account.feature_enabled?('customer_data_export')
  end
end
