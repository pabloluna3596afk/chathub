# == Schema Information
#
# Table name: label_learning_examples
#
#  id                   :bigint           not null, primary key
#  embedding            :vector(256)      not null
#  label_ids            :integer          default([]), not null, is an Array
#  learned_at           :datetime
#  predicted_confidence :float
#  prediction_hit       :boolean
#  created_at           :datetime         not null
#  updated_at           :datetime         not null
#  account_id           :bigint           not null
#  conversation_id      :bigint           not null
#  predicted_label_id   :integer
#
# One row per conversation the team has labelled: the meaning vector of what the customer wrote (never the text), the
# labels the team chose, and what ChatHub would have proposed BEFORE seeing them. The rows are the examples and the
# score card at once: an example counts as an attempt when it carries a prediction.
class LabelLearning::Example < ApplicationRecord
  self.table_name = 'label_learning_examples'

  belongs_to :account
  belongs_to :conversation

  has_neighbors :embedding, normalize: true

  scope :learned, -> { where.not(learned_at: nil) }
  # What can teach: learned, and the team left at least one label on it.
  scope :usable, -> { learned.where('cardinality(label_ids) > 0') }
  scope :scored, -> { where.not(predicted_label_id: nil).where.not(prediction_hit: nil) }
end
