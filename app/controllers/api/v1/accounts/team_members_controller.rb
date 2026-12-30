class Api::V1::Accounts::TeamMembersController < Api::V1::Accounts::BaseController
  before_action :fetch_team
  before_action :check_authorization
  before_action :validate_member_id_params, only: [:create, :update, :destroy]

  def index
    @team_members = @team.team_members.map(&:user)
  end

  def create
    ActiveRecord::Base.transaction do
      @team_members = @team.add_members(members_to_be_added_ids)
    end
  end

  def update
    ActiveRecord::Base.transaction do
      @team.add_members(members_to_be_added_ids)
      @team.remove_members(members_to_be_removed_ids)
    end
    @team_members = @team.members
    render action: 'create'
  end

  def destroy
    ActiveRecord::Base.transaction do
      @team.remove_members(@member_ids)
    end
    head :ok
  end

  private

  def members_to_be_added_ids
    @member_ids - current_members_ids
  end

  def members_to_be_removed_ids
    current_members_ids - @member_ids
  end

  def current_members_ids
    @current_members_ids ||= @team.members.pluck(:id)
  end

  def fetch_team
    @team = Current.account.teams.find(params[:team_id])
  end

  def requested_member_ids
    return params[:user_ids] unless request.media_type == 'application/json' && request.raw_post.present?

    payload = ActiveSupport::JSON.decode(request.raw_post)
    payload['user_ids'] if payload.is_a?(Hash)
  end

  def validate_member_id_params
    @member_ids = requested_member_ids
    valid = @member_ids.is_a?(Array) && @member_ids.all?(Integer) && @member_ids == params[:user_ids]
    return render_could_not_create_error('Invalid User IDs') unless valid

    invalid_ids = @member_ids - @team.account.user_ids

    render json: { error: 'Invalid User IDs' }, status: :unauthorized and return if invalid_ids.present?
  end
end
