require 'rails_helper'

RSpec.describe PipelineStage do
  let(:account) { create(:account) }
  let(:stage) { described_class.new(account: account, name: 'Stage') }

  it 'validates configuration values' do
    expect(stage).to be_valid
    stage.assign_attributes(name: 'x' * 41, kind: 'invalid', color: 'red', stale_after_days: 91, position: -1, system_key: 'invalid')
    expect(stage).not_to be_valid
    expect(stage.errors.attribute_names).to include(:name, :kind, :color, :stale_after_days, :position, :system_key)
  end

  it 'enforces case-insensitive uniqueness at the database boundary' do
    stage.save!
    duplicate = stage.dup
    duplicate.name = 'STAGE'
    expect { duplicate.save!(validate: false) }.to raise_error(ActiveRecord::RecordNotUnique)
  end

  it 'enforces system key uniqueness per account' do
    stage.update!(system_key: 'new')
    duplicate = described_class.new(account: account, name: 'Second', system_key: 'new')
    expect(duplicate).not_to be_valid
    expect(duplicate.errors[:system_key]).to be_present
  end

  it 'does not seed stages when the flag is enabled' do
    account.enable_features!('sales_pipeline')
    expect(account.pipeline_stages).to be_empty
    expect(account.opportunity_lost_reasons).to be_empty
  end
end
