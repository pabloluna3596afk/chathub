class SalesPipelinePolicy < ApplicationPolicy
  def index?
    account_user&.administrator? || account_user&.agent?
  end

  alias show? index?

  def create?
    account_user&.administrator?
  end

  def update?
    create?
  end

  alias activate? create?
  alias reorder? create?

  def destroy?
    create?
  end
end
