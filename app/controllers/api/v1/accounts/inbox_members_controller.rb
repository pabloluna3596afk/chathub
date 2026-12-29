class Api::V1::Accounts::InboxMembersController < Api::V1::Accounts::BaseController
  before_action :fetch_inbox
  before_action :check_authorization, only: [:create, :update, :destroy]
  before_action :validate_member_ids, only: [:create, :update, :destroy]
  before_action :current_agents_ids, only: [:create, :update]

  def show
    authorize @inbox, :show?
    fetch_updated_agents
  end

  def create
    ActiveRecord::Base.transaction do
      @inbox.add_members(agents_to_be_added_ids)
    end
    fetch_updated_agents
  end

  def update
    update_agents_list
    fetch_updated_agents
  end

  def destroy
    ActiveRecord::Base.transaction do
      @inbox.remove_members(@member_ids)
    end
    head :ok
  end

  private

  def check_authorization
    authorize @inbox
  end

  def validate_member_ids
    @member_ids = requested_member_ids
    valid = @member_ids.is_a?(Array) && @member_ids.all?(Integer) && @member_ids == params[:user_ids]
    valid &&= (@member_ids - Current.account.users.where(id: @member_ids).ids).empty?
    render_could_not_create_error('Invalid User IDs') unless valid
  end

  def requested_member_ids
    return params[:user_ids] unless request.media_type == 'application/json' && request.raw_post.present?

    payload = ActiveSupport::JSON.decode(request.raw_post)
    payload['user_ids'] if payload.is_a?(Hash)
  end

  def fetch_updated_agents
    @agents = Current.account.users.where(id: @inbox.members.select(:user_id))
  end

  def update_agents_list
    # get all the user_ids which the inbox currently has as members.
    # get the list of  user_ids from params
    # the missing ones are the agents which are to be deleted from the inbox
    # the new ones are the agents which are to be added to the inbox
    ActiveRecord::Base.transaction do
      @inbox.add_members(agents_to_be_added_ids)
      @inbox.remove_members(agents_to_be_removed_ids)
    end
  end

  def agents_to_be_added_ids
    @member_ids - @current_agents_ids
  end

  def agents_to_be_removed_ids
    @current_agents_ids - @member_ids
  end

  def current_agents_ids
    @current_agents_ids = @inbox.members.pluck(:id)
  end

  def fetch_inbox
    @inbox = Current.account.inboxes.find(params[:inbox_id])
  end
end
