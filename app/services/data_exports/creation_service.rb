class DataExports::CreationService
  def initialize(account:, initiated_by:, options:, type: 'contacts')
    @account = account
    @initiated_by = initiated_by
    @options = options
    @type = type
  end

  def perform(replacing: nil)
    membership = @account.account_users.find_by(user_id: @initiated_by.id)
    policy = DataExportPolicy.new({ user: @initiated_by, account: @account, account_user: membership }, DataExport)
    permitted = @type == 'conversations' ? policy.conversations? : policy.create?
    raise Pundit::NotAuthorizedError unless permitted

    export = DataExports::Admission.new(@account).create!(requester: @initiated_by, type: @type, options: validated_options, replacing: replacing)
    self.class.enqueue(export)
  end

  def self.enqueue(export)
    job = export.data_type == 'contacts' ? DataExports::ContactsJob : DataExports::ConversationsJob
    run_id = export.active_run_id
    ActiveRecord.after_all_transactions_commit { job.perform_later(export, run_id) }
    export
  end

  private

  def validated_options
    case @type
    when 'contacts'
      selection = DataExports::ContactSelection.new(account: @account, user: @initiated_by, options: @options).validate!
      upper_id = selection.contacts.maximum(:id) || 0
      selection.options.merge(column_names: selection.columns.uniq, contact_selection_max_id: upper_id,
                              contact_visibility_signature: selection.visibility_signature(upper_id: upper_id))
    when 'conversations'
      options = DataExports::Conversations::Options.new(account: @account, options: @options).validate!
      DataExports::Conversations::Selection.new(account: @account, user: @initiated_by, filters: options.filters,
                                                payload: options.payload, list_filters: options.list_filters).scope.limit(1).load
      options.stored_options
    else
      raise DataExports::InvalidOptions, I18n.t('data_exports.errors.invalid_type')
    end
  rescue CustomExceptions::CustomFilter::InvalidAttribute, CustomExceptions::CustomFilter::InvalidOperator,
         CustomExceptions::CustomFilter::InvalidQueryOperator, CustomExceptions::CustomFilter::InvalidValue => e
    raise DataExports::InvalidOptions, e.message
  end
end
