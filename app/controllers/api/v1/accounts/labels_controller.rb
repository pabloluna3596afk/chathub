class Api::V1::Accounts::LabelsController < Api::V1::Accounts::BaseController
  before_action :fetch_label, except: [:index, :create, :conversation_counts, :deletion_preview]
  before_action :check_authorization

  def index
    @labels = policy_scope(Current.account.labels)
  end

  def show; end

  def conversation_counts
    render json: { payload: Labels::ConversationCountsService.new(account: Current.account, user: Current.user).perform }
  end

  def create
    @label = Current.account.labels.create!(permitted_params)
  end

  def deletion_preview
    ids = params[:ids]
    unless ids.is_a?(Array) && ids.present? && ids.all? { |id| id.is_a?(Integer) && id.positive? }
      return render json: { error: 'ids must be a non-empty array of positive integers' }, status: :unprocessable_entity
    end

    labels = Current.account.labels.where(id: ids.uniq).to_a
    raise ActiveRecord::RecordNotFound unless labels.size == ids.uniq.size

    render json: Labels::DeletionPreviewService.new(account: Current.account, labels: labels).perform
  end

  def update
    @label.update!(permitted_params)
  end

  def destroy
    @label.with_lock do
      Labels::DestroyService.new(label_title: @label.title, account_id: Current.account.id, label_deleted_at: Time.current).perform
      @label.destroy!
    end
    head :ok
  end

  private

  def fetch_label
    @label = Current.account.labels.find(params[:id])
  end

  def permitted_params
    params.require(:label).permit(:title, :description, :color, :show_on_sidebar)
  end
end
