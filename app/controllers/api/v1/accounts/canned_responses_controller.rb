class Api::V1::Accounts::CannedResponsesController < Api::V1::Accounts::BaseController
  before_action :fetch_canned_response, only: [:update, :destroy, :approve, :reject]
  before_action :check_authorization, only: [:update, :destroy, :approve, :reject]
  before_action :validate_files, only: [:create, :update]

  def index
    responses = canned_responses.with_attached_files.with_attached_inline_images.includes(:created_by, :reviewed_by)
    render json: responses.map { |response| response_json(response) }
  end

  def create
    authorize(CannedResponse)
    @canned_response = Current.account.canned_responses.new(
      canned_response_params.except(:visibility, :approval_status).merge(created_by_id: current_user.id)
    )
    @canned_response.visibility = canned_response_params[:visibility] if canned_response_params[:visibility].present?
    @canned_response.apply_create_rules(current_user)
    @canned_response.save!
    render json: response_json(@canned_response)
  end

  def update
    @canned_response.assign_attributes(canned_response_params.except(:visibility, :approval_status))
    @canned_response.visibility = canned_response_params[:visibility] if current_user.administrator? && canned_response_params[:visibility].present?
    @canned_response.apply_update_rules(current_user)
    @canned_response.save!
    render json: response_json(@canned_response)
  end

  def approve
    visibility = params[:visibility].presence || 'personal'
    unless %w[personal global].include?(visibility)
      render json: { error: 'Invalid visibility' }, status: :unprocessable_entity
      return
    end

    @canned_response.approve!(current_user, visibility: visibility)
    render json: response_json(@canned_response)
  end

  def reject
    @canned_response.reject!(current_user)
    render json: response_json(@canned_response)
  end

  def destroy
    @canned_response.destroy!
    head :ok
  end

  private

  def fetch_canned_response
    @canned_response = Current.account.canned_responses.find(params[:id])
  end

  def check_authorization
    authorize(@canned_response) if @canned_response.present?
  end

  def canned_response_params
    permitted = params.expect(canned_response: [:short_code, :content, :category, :visibility, :approval_status])
    params.key?(:files) ? permitted.merge(files: file_blobs) : permitted
  end

  def validate_files
    return unless params.key?(:files)
    return if params[:files].is_a?(Array) && params[:files].all?(String) && file_blobs.all?

    render_could_not_create_error(I18n.t('errors.attachments.invalid'))
  end

  def file_blobs
    @file_blobs ||= params[:files].uniq.first(Message::NUMBER_OF_PERMITTED_ATTACHMENTS + 1).map do |signed_id|
      AccountBlobFinder.new(Current.account).find_signed(signed_id)
    end
  end

  def canned_responses
    # Slash/`/` search and reply picker pass usable=true (approved only).
    query_params = params.to_unsafe_h
    query_params[:usable] = true if params[:search].present? && params[:usable].nil?

    records = CannedResponse.with_visibility(current_user, query_params)
    records = records.where(category: params[:category]) if params[:category].present?

    if params[:search]
      search = params[:search].delete("\0")
      records
        .where(
          'short_code ILIKE :search OR content ILIKE :search OR COALESCE(category, \'\') ILIKE :search',
          search: "%#{search}%"
        )
        .order_by_search(search)
    else
      records.order(:id)
    end
  end

  def response_json(response)
    response.as_json.merge(
      files: response.files.map { |file| file_json(file) },
      inline_images: response.inline_images.map { |file| file_json(file) },
      created_by: user_trace_json(response.created_by),
      reviewed_by: user_trace_json(response.reviewed_by)
    )
  end

  def file_json(file)
    {
      signed_id: file.signed_id, filename: file.filename.to_s, content_type: file.content_type,
      byte_size: file.byte_size, file_url: rails_blob_url(file)
    }
  end

  def user_trace_json(user)
    return unless user

    { id: user.id, available_name: user.available_name, email: user.email, avatar_url: user.avatar_url }
  end
end
