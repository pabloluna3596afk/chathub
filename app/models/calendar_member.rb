class CalendarMember < ApplicationRecord
  belongs_to :account
  belongs_to :calendar_connection_calendar
  belongs_to :user

  validates :user_id, uniqueness: { scope: :calendar_connection_calendar_id }
  validate :account_membership

  private

  def account_membership
    errors.add(:calendar_connection_calendar, :invalid) unless calendar_connection_calendar&.account_id == account_id
    errors.add(:user, :invalid) unless account.account_users.exists?(user_id: user_id)
  end
end
