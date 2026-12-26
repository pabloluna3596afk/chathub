# == Schema Information
#
# Table name: label_learning_suggestions
#
#  id              :bigint           not null, primary key
#  calculated_at   :datetime         not null
#  confidence      :float
#  incoming_count  :integer          default(0), not null
#  status          :integer          default("pending"), not null
#  created_at      :datetime         not null
#  updated_at      :datetime         not null
#  account_id      :bigint           not null
#  conversation_id :bigint           not null
#  label_id        :integer
#
# What ChatHub proposed for an unlabelled chat. `pending` has a label to show; `unmatched` means it looked and found
# nothing worth proposing; `dismissed` is the team's ×, for everyone, and is never proposed again.
class LabelLearning::Suggestion < ApplicationRecord
  self.table_name = 'label_learning_suggestions'

  belongs_to :account
  belongs_to :conversation

  enum :status, { pending: 0, unmatched: 1, dismissed: 2 }

  # A proposal that was (or could have been) on screen. These chats are not counted in the hit rate.
  scope :proposed, -> { where.not(label_id: nil) }
end
