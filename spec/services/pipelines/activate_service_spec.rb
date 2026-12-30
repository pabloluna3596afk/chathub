require 'rails_helper'

RSpec.describe Pipelines::ActivateService do
  let(:account) { create(:account, locale: 'es') }

  it 'creates six Spanish stages and six complete loss reasons atomically' do
    response = described_class.new(account: account).perform

    expect(account.pipeline_stages.ordered.pluck(:name)).to eq(['Nuevo', 'En conversación', 'Interesado', 'Cotización', 'Ganado', 'Perdido'])
    expect(account.opportunity_lost_reasons.ordered.pluck(:name)).to eq(['Precio', 'No respondió', 'Compró en otro lado', 'No era lo que buscaba',
                                                                         'Sin stock', 'Otro'])
    expect(response[:activated]).to be(true)
  end

  it 'is idempotent and preserves edited stages, reasons and settings' do
    described_class.new(account: account, auto_create_inbox_ids: []).perform
    stage = account.pipeline_stages.find_by!(system_key: 'new')
    stage.update!(name: 'Lead', color: 'iris', position: 3)
    reason = account.opportunity_lost_reasons.first
    reason.update!(name: 'Renamed', archived_at: Time.current)
    account.opportunity_lost_reasons.where.not(id: reason.id).last.destroy!
    account.update!(locale: 'en')
    inbox = create(:inbox, account: account)
    account.update!(pipeline_auto_create_inbox_ids: [inbox.id])

    described_class.new(account: account, auto_create_inbox_ids: []).perform

    expect(stage.reload).to have_attributes(name: 'Lead', color: 'iris', position: 3)
    expect(account.reload.pipeline_auto_create_inbox_ids).to eq([inbox.id])
    expect(account.pipeline_stages.count).to eq(6)
    expect(account.opportunity_lost_reasons.count).to eq(5)
    expect(reason.reload).to have_attributes(name: 'Renamed')
    expect(account.opportunity_lost_reasons.where(name: 'Price')).to be_empty
    expect(account.opportunity_lost_reasons.where(name: 'Other')).to be_empty
  end
end
