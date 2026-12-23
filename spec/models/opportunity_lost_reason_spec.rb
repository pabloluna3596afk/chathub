require 'rails_helper'

RSpec.describe OpportunityLostReason do
  let(:account) { create(:account) }
  let(:reason) { described_class.new(account: account, name: 'Reason') }

  it 'validates name and position' do
    expect(reason).to be_valid
    reason.assign_attributes(name: 'x' * 61, position: -1)
    expect(reason).not_to be_valid
    expect(reason.errors.attribute_names).to include(:name, :position)
  end

  it 'enforces case-insensitive uniqueness in the database' do
    reason.save!
    duplicate = reason.dup
    duplicate.name = 'REASON'
    expect { duplicate.save!(validate: false) }.to raise_error(ActiveRecord::RecordNotUnique)
  end

  it 'does not count archived reasons toward the active limit' do
    20.times { |index| described_class.create!(account: account, name: "Archived #{index}", archived_at: Time.current) }
    expect(reason).to be_valid
  end
end
