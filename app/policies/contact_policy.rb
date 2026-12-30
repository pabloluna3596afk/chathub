class ContactPolicy < ApplicationPolicy
  def index?
    contact_access.readable?
  end

  def active?
    index?
  end

  def import?
    @account_user.administrator?
  end

  def export?
    contact_access.export?
  end

  def search?
    index?
  end

  def filter?
    index?
  end

  def update?
    show?
  end

  def contactable_inboxes?
    show?
  end

  def destroy_custom_attributes?
    update?
  end

  def show?
    return contact_access.readable? if record.is_a?(Class)

    contact_access.perform.exists?(id: record.id)
  end

  def merge?
    update?
  end

  def create?
    index?
  end

  def avatar?
    update?
  end

  def destroy?
    @account_user&.administrator?
  end

  private

  def contact_access
    @contact_access ||= Contacts::PermissionFilterService.new(account.contacts, user, account, membership: account_user)
  end
end

ContactPolicy.prepend_mod_with('ContactPolicy')
