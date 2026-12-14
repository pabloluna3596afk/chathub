class ContactOwnerRouting < ApplicationRecord
  belongs_to :conversation

  validates :token, :state, :inbox_id, presence: true
  validates :state, inclusion: { in: %w[awaiting_input normal reserved assigned manual] }

  scope :waiting, -> { where(state: 'reserved') }

  def reservation_data
    return unless state == 'reserved'

    { owner_id: owner_id, expires_at: expires_at.iso8601 }
  end
end
