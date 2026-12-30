class CalendarServiceResource < ApplicationRecord
  belongs_to :account
  belongs_to :calendar_service
  belongs_to :calendar_resource

  validates :calendar_resource_id, uniqueness: { scope: :calendar_service_id }
  validate :ownership

  private

  def ownership
    [:calendar_service, :calendar_resource].each do |relation|
      errors.add(relation, :invalid) if public_send(relation)&.account_id != account_id
    end
  end
end
