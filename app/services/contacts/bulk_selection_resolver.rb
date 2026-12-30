class Contacts::BulkSelectionResolver
  def initialize(account:, user:, params:)
    @account = account
    @user = user
    @params = params.deep_symbolize_keys
  end

  def contact_ids
    return visible_contacts.where(id: explicit_ids).pluck(:id) unless select_all?

    scope.pluck(:id)
  end

  private

  def select_all?
    ActiveModel::Type::Boolean.new.cast(@params[:select_all])
  end

  def explicit_ids
    Array(@params[:ids]).map { |id| id.to_i }.reject(&:zero?).uniq
  end

  # Same people the list shows: the search narrows the filter or label in use.
  def scope
    search = @params[:search].to_s
    return listed_contacts if search.blank?
    return visible_contacts.text_search(search) unless filter_payload? || @params[:label].present?

    listed_contacts.text_search(search)
  end

  def listed_contacts
    if filter_payload?
      Contacts::FilterService.new(@account, @user, filter_params).perform[:contacts]
    elsif @params[:label].present?
      resolved_contacts.tagged_with(@params[:label], any: true)
    elsif ActiveModel::Type::Boolean.new.cast(@params[:active])
      resolved_contacts.where(id: online_contact_ids)
    else
      resolved_contacts
    end
  end

  def filter_payload?
    payload = @params[:payload]
    payload.present? && Array(payload).any?
  end

  def filter_params
    { payload: @params[:payload] }.with_indifferent_access
  end

  def resolved_contacts
    visible_contacts.resolved_contacts(use_crm_v2: @account.feature_enabled?('crm_v2'))
  end

  def visible_contacts
    Contacts::PermissionFilterService.new(@account.contacts, @user, @account).perform
  end

  def online_contact_ids
    ::OnlineStatusTracker.get_available_contact_ids(@account.id)
  end
end
