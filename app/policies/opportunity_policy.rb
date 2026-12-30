class OpportunityPolicy < ApplicationPolicy
  def index?
    account_user&.administrator? || account_user&.agent?
  end

  def show?
    index?
  end

  def create?
    index?
  end

  def update?
    index?
  end

  alias move? update?
  alias win? update?
  alias lose? update?
  alias reopen? update?
  alias board? index?

  def destroy?
    account_user&.administrator?
  end

  class Scope < ApplicationPolicy::Scope
    def resolve
      Opportunities::PermissionFilterService.new(scope.where(account_id: account.id), user, account).perform
    end
  end
end
