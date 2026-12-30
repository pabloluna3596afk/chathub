class Api::V1::Accounts::ContactsController < Api::V1::Accounts::BaseController
  include Sift
  include DataExportRequestParameters
  sort_on :email, type: :string
  sort_on :name, internal_name: :order_on_name, type: :scope, scope_params: [:direction]
  sort_on :phone_number, type: :string
  sort_on :last_activity_at, internal_name: :order_on_last_activity_at, type: :scope, scope_params: [:direction]
  sort_on :created_at, internal_name: :order_on_created_at, type: :scope, scope_params: [:direction]
  sort_on :company_name, internal_name: :order_on_company_name, type: :scope, scope_params: [:direction]
  sort_on :city, internal_name: :order_on_city, type: :scope, scope_params: [:direction]
  sort_on :country, internal_name: :order_on_country_name, type: :scope, scope_params: [:direction]
  sort_on :document_number, internal_name: :order_on_document_number, type: :scope, scope_params: [:direction]
  sort_on :assigned_agent, internal_name: :order_on_assigned_agent, type: :scope, scope_params: [:direction]
  sort_on :identifier, internal_name: :order_on_identifier, type: :scope, scope_params: [:direction]
  sort_on :blocked, internal_name: :order_on_blocked, type: :scope, scope_params: [:direction]
  sort_on :labels, internal_name: :order_on_labels, type: :scope, scope_params: [:direction]

  RESULTS_PER_PAGE = 15
  ALLOWED_PER_PAGE = [15, 25, 50, 100].freeze

  before_action :fetch_contact, only: [:show, :update, :destroy, :avatar, :contactable_inboxes, :destroy_custom_attributes]
  before_action :check_authorization
  before_action :validate_manual_creation, only: [:create], if: :manual_creation?
  before_action :validate_contact_identity_access, only: [:create]
  before_action :ensure_customer_data_download_enabled, only: [:export]
  before_action :validate_contact_owner_request, only: [:create, :update, :export]
  before_action :validate_contact_owner_sort, only: [:index, :search, :active, :filter]
  before_action :set_current_page, only: [:index, :active, :search, :filter]
  before_action :set_results_per_page, only: [:index, :active, :search, :filter]
  before_action :set_include_contact_inboxes, only: [:index, :active, :search, :filter, :show, :update]

  def index
    @contacts = fetch_contacts(resolved_contacts)
    @contacts_count = @contacts.total_count
    @unfiltered_contacts_count = @contacts_count
    preload_contact_list_labels
  end

  def search
    render json: { error: 'Specify search string with parameter q' }, status: :unprocessable_entity if params[:q].blank? && return

    # Without a label the search also finds visitors who only left a name, whom the list itself leaves out.
    base = params[:labels].present? ? resolved_contacts : visible_contacts
    @unfiltered_contacts_count = base.count
    contacts = base.text_search(params[:q])
    @total_contacts_count = contacts.count
    @contacts = fetch_contacts_with_has_more(contacts)
    preload_contact_list_labels
  end

  def import
    render json: { error: I18n.t('errors.contacts.import.failed') }, status: :unprocessable_entity and return if params[:import_file].blank?

    ActiveRecord::Base.transaction do
      import = Current.account.data_imports.create!(data_type: 'contacts')
      import.import_file.attach(params[:import_file])
    end

    head :ok
  end

  def export
    options = export_request_parameters
    DataExports::CreationService.new(account: Current.account, initiated_by: Current.user, options: options, type: 'contacts').perform
    head :ok, message: I18n.t('errors.contacts.export.success')
  rescue DataExports::Admission::CapacityExceeded
    render json: { code: 'export_limit_reached', message: I18n.t('data_exports.errors.capacity_full') }, status: :conflict
  rescue DataExports::InvalidOptions => e
    render json: { message: e.message }, status: :unprocessable_entity
  end

  # returns online contacts
  def active
    contacts = visible_contacts.where(id: ::OnlineStatusTracker
                  .get_available_contact_ids(Current.account.id))
    @contacts = fetch_contacts(contacts)
    @contacts_count = @contacts.total_count
    @unfiltered_contacts_count = @contacts_count
    preload_contact_list_labels
  end

  def show
    set_contact_conversation_metrics
  end

  def filter
    result = ::Contacts::FilterService.new(Current.account, Current.user, params.permit!).perform
    contacts = result[:contacts]
    @unfiltered_contacts_count = resolved_contacts.count
    @contacts_count = result[:count]
    if params[:q].present?
      contacts = contacts.text_search(params[:q])
      @contacts_count = contacts.count
    end
    @contacts = fetch_contacts(contacts)
    preload_contact_list_labels
  rescue CustomExceptions::CustomFilter::InvalidAttribute,
         CustomExceptions::CustomFilter::InvalidOperator,
         CustomExceptions::CustomFilter::InvalidQueryOperator,
         CustomExceptions::CustomFilter::InvalidValue => e
    render_could_not_create_error(e.message)
  end

  def contactable_inboxes
    @all_contactable_inboxes = Contacts::ContactableInboxesService.new(contact: @contact).get
    @contactable_inboxes = @all_contactable_inboxes.select { |contactable_inbox| policy(contactable_inbox[:inbox]).show? }
  end

  # TODO : refactor this method into dedicated contacts/custom_attributes controller class and routes
  def destroy_custom_attributes
    @contact.custom_attributes = Variables::Writer.new(account: Current.account).remove(
      scope: 'contact', current: @contact.custom_attributes, keys: params[:custom_attributes]
    )
    @contact.save!
  end

  def create
    ActiveRecord::Base.transaction do
      @contact = Current.account.contacts.new(permitted_params.except(:avatar_url))
      @contact.contact_type = :lead if manual_creation?
      @contact.assigned_agent_id = initial_contact_owner
      @contact.save!
      @contact_inbox = build_contact_inbox
      visible_contacts.find(@contact.id)
      process_avatar_from_url
    end
  end

  def update
    @contact.with_lock do
      @contact.assign_attributes(contact_update_params)
      @contact.assigned_agent_id = permitted_assigned_agent_id
      @contact.save!
    end
    process_avatar_from_url
  end

  def destroy
    if ::OnlineStatusTracker.get_presence(
      @contact.account.id, 'Contact', @contact.id
    )
      return render_error({ message: I18n.t('contacts.online.delete', contact_name: @contact.name.capitalize) },
                          :unprocessable_entity)
    end

    @contact.destroy!
    head :ok
  end

  def avatar
    @contact.avatar.purge if @contact.avatar.attached?
    @contact
  end

  private

  def initial_contact_owner
    requested_owner = permitted_assigned_agent_id
    return requested_owner if params[:inbox_id].present?

    access = Contacts::PermissionFilterService.new(Current.account.contacts, Current.user, Current.account)
    access.visibility == 'inbox' ? requested_owner || Current.user.id : requested_owner
  end

  def validate_contact_identity_access
    matches = Current.account.contacts.none
    %w[phone_number email identifier document_number].each do |field|
      value = params[field]
      next unless value.is_a?(String) && value.present?

      match = if field == 'email'
                Current.account.contacts.where('LOWER(email) = ?', value.downcase)
              else
                Current.account.contacts.where(field => value)
              end
      matches = matches.or(match)
    end
    return unless matches.where.not(id: visible_contacts.select(:id)).exists?

    render_could_not_create_error(I18n.t('errors.contacts.hidden_identity'))
  end

  def manual_creation?
    params[:manual_creation] == true
  end

  def validate_manual_creation
    has_name = params[:name].is_a?(String) && params[:name].strip.present?
    has_identifier = %w[phone_number email document_number identifier].any? { |field| params[field].is_a?(String) && params[field].strip.present? }
    return if has_name && has_identifier

    render_could_not_create_error(I18n.t('errors.contacts.manual_creation'))
  end

  # TODO: Move this to a finder class
  def resolved_contacts
    return @resolved_contacts if @resolved_contacts

    @resolved_contacts = visible_contacts.resolved_contacts(use_crm_v2: Current.account.feature_enabled?('crm_v2'))

    @resolved_contacts = @resolved_contacts.tagged_with(params[:labels], any: true) if params[:labels].present?
    @resolved_contacts
  end

  def set_current_page
    @current_page = params[:page] || 1
  end

  def set_results_per_page
    requested = params[:per_page].to_i
    @results_per_page = ALLOWED_PER_PAGE.include?(requested) ? requested : RESULTS_PER_PAGE
  end

  def fetch_contacts(contacts)
    # Build includes hash to avoid separate query when contact_inboxes are needed
    includes_hash = { avatar_attachment: [:blob], assigned_agent: [:account_users, { avatar_attachment: [:blob] }] }
    includes_hash[:contact_inboxes] = { inbox: :channel } if @include_contact_inboxes

    apply_contact_sort(contacts)
      .includes(includes_hash)
      .page(@current_page)
      .per(@results_per_page)
  end

  def fetch_contacts_with_has_more(contacts)
    includes_hash = { avatar_attachment: [:blob], assigned_agent: [:account_users, { avatar_attachment: [:blob] }] }
    includes_hash[:contact_inboxes] = { inbox: :channel } if @include_contact_inboxes

    # Calculate offset manually to fetch one extra record for has_more check
    offset = (@current_page.to_i - 1) * @results_per_page
    results = apply_contact_sort(contacts)
              .includes(includes_hash)
              .offset(offset)
              .limit(@results_per_page + 1)
              .to_a

    @has_more = results.size > @results_per_page
    results = results.first(@results_per_page) if @has_more
    @contacts_count = results.size
    results
  end

  def apply_contact_sort(contacts)
    sort_param = params[:sort].to_s
    match = sort_param.match(/\A(-?)custom:(.+)\z/)
    return filtrate(contacts) unless match

    direction = match[1] == '-' ? 'DESC' : 'ASC'
    attribute_key = match[2]
    definition = contact_custom_attribute_definitions[attribute_key]
    return filtrate(contacts) unless definition

    # Formula attrs always store computed numbers; treat as numeric even if mistyped as text.
    numeric = definition.number? || definition.currency? || definition.percent? || definition.formula?
    contacts.order_on_custom_attribute(attribute_key, direction, numeric: numeric)
  end

  def contact_custom_attribute_keys
    contact_custom_attribute_definitions.keys
  end

  def contact_custom_attribute_definitions
    @contact_custom_attribute_definitions ||= Current.account.custom_attribute_definitions
                                                     .contact_attribute
                                                     .index_by(&:attribute_key)
  end

  def build_contact_inbox
    return if params[:inbox_id].blank?

    inbox = Current.account.inboxes.find(params[:inbox_id])
    authorize inbox, :show?
    ContactInboxBuilder.new(
      contact: @contact,
      inbox: inbox,
      source_id: params[:source_id]
    ).perform
  end

  def permitted_params
    if params.key?(:custom_attributes)
      Variables::Writer.new(account: Current.account).patch(
        scope: 'contact', current: @contact&.custom_attributes || {}, values: params[:custom_attributes]
      )
    end

    params.permit(:name, :identifier, :document_number, :email, :phone_number, :avatar, :blocked, :chat_bot, :avatar_url,
                  additional_attributes: {}, custom_attributes: {})
  end

  def contact_custom_attributes
    return @contact.custom_attributes.merge(permitted_params[:custom_attributes]) if permitted_params[:custom_attributes]

    @contact.custom_attributes
  end

  def contact_additional_attributes
    return @contact.additional_attributes.merge(permitted_params[:additional_attributes]) if permitted_params[:additional_attributes]

    @contact.additional_attributes
  end

  def contact_update_params
    permitted_params.except(:custom_attributes, :avatar_url)
                    .merge({ custom_attributes: contact_custom_attributes })
                    .merge({ additional_attributes: contact_additional_attributes })
  end

  def set_include_contact_inboxes
    @include_contact_inboxes = if params[:include_contact_inboxes].present?
                                 params[:include_contact_inboxes] == 'true'
                               else
                                 true
                               end
  end

  def fetch_contact
    contact_scope = visible_contacts
    contact_scope = contact_scope.includes(contact_inboxes: [:inbox]) if @include_contact_inboxes
    @contact = contact_scope.find(params[:id])
  end

  def process_avatar_from_url
    ::Avatar::AvatarFromUrlJob.perform_later(@contact, params[:avatar_url]) if params[:avatar_url].present?
  end

  def render_error(error, error_status)
    render json: error, status: error_status
  end

  def validate_contact_owner_sort
    return unless %w[assigned_agent -assigned_agent].include?(params[:sort])

    Contacts::OwnerFeatureGate.ensure_available!(Current.account)
  end

  def validate_contact_owner_request
    if action_name == 'export'
      return Contacts::OwnerFeatureGate.validate_surface!(
        Current.account, columns: params[:column_names], payload: params[:payload]
      )
    end
    return unless params.key?(:assigned_agent_id)
    return params.delete(:assigned_agent_id) if params[:assigned_agent_id].nil? && !Current.account.contact_owner_enabled?

    Contacts::OwnerFeatureGate.ensure_available!(Current.account)
    validate_assigned_agent_id
  end

  def validate_assigned_agent_id
    requested_id = params[:assigned_agent_id]
    return if requested_id.nil?
    return if requested_id.is_a?(Integer) && requested_id.positive? && Current.account.users.exists?(id: requested_id)

    render_could_not_create_error(I18n.t('contact_owner.invalid_agent'))
  end

  def permitted_assigned_agent_id
    return @contact.assigned_agent_id unless params.key?(:assigned_agent_id)

    requested_id = params[:assigned_agent_id]

    return requested_id if admin?

    current_user_id = Current.user&.id
    current_owner_id = @contact.assigned_agent_id

    # Agents can self-assign unassigned contacts
    if current_owner_id.blank? && requested_id.to_i == current_user_id
      current_user_id
    # Agents can release contacts assigned to themselves
    elsif current_owner_id == current_user_id && requested_id.blank?
      nil
    else
      # Silently ignore any other change attempt
      @contact.assigned_agent_id
    end
  end

  def admin?
    Current.account_user&.administrator?
  end

  def preload_contact_list_labels
    contact_records = @contacts.respond_to?(:to_a) ? @contacts.to_a : Array(@contacts)
    @contact_labels_by_id = Contacts::LabelsPreloader.call(
      account: Current.account,
      contact_ids: contact_records.map(&:id)
    )
  end

  def set_contact_conversation_metrics
    conversations = Current.account.conversations.where(contact_id: @contact.id)
    conversations = Conversations::PermissionFilterService.new(
      conversations,
      Current.user,
      Current.account
    ).perform

    # group(:status).count may key by enum integer or string name depending on Rails/PG
    status_counts = Hash.new(0)
    conversations.reorder(nil).group(:status).count.each do |key, count|
      status_name = key.is_a?(Integer) ? Conversation.statuses.key(key) : key.to_s
      status_counts[status_name] += count if status_name.present?
    end

    @contact_conversation_metrics = {
      conversations_count: status_counts.values.sum,
      open_conversations_count: status_counts['open'] + status_counts['pending'],
      resolved_conversations_count: status_counts['resolved']
    }
  end
end

Api::V1::Accounts::ContactsController.prepend_mod_with('Api::V1::Accounts::ContactsController')
