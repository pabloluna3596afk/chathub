require 'rails_helper'

RSpec.describe Opportunities::StaleAlertsJob do
  let(:account) { create(:account, locale: 'es').tap { |record| record.enable_features!('sales_pipeline') } }
  let(:inbox) { create(:inbox, account: account) }
  let!(:admin) { create(:user, account: account, role: :administrator) }
  let(:owner) { create(:user, account: account, role: :agent).tap { |user| create(:inbox_member, user: user, inbox: inbox) } }
  let(:outsider) { create(:user, account: account, role: :agent) }
  let(:contact) { create(:contact, account: account, name: 'Valentina Ruiz') }
  let(:conversation) { create(:conversation, account: account, inbox: inbox, contact: contact) }
  let(:stage) { travel_to(1.month.ago) { create(:pipeline_stage, account: account, name: 'Cotización', stale_after_days: 5) } }
  let(:other_stage) { travel_to(1.month.ago) { create(:pipeline_stage, account: account, name: 'Interesado', stale_after_days: 2) } }

  def create_sale(**attributes)
    create(:opportunity, account: account, contact: contact, pipeline_stage: stage, conversation: conversation, inbox_id: inbox.id,
                         assignee: owner, stage_entered_at: 5.days.ago - 1.minute, **attributes)
  end

  def alerts
    Notification.opportunity_stale.order(:id)
  end

  def run
    described_class.perform_now(account.id)
  end

  it 'tells the owner once, with the conversation as main actor and the sale as secondary' do
    sale = create_sale
    updated_at = sale.reload.updated_at

    2.times { run }

    expect(alerts.sole).to have_attributes(user: owner, primary_actor: conversation, secondary_actor: sale,
                                           meta: { 'days' => 5, 'stage' => 'Cotización' })
    expect(alerts.sole.push_message_body).to eq('La venta de Valentina Ruiz lleva 5 días en la etapa «Cotización»')
    owner.update!(ui_settings: { 'locale' => 'en' })
    expect(alerts.sole.push_message_title).to eq("Valentina Ruiz's sale has been in Cotización for 5 days")
    expect(sale.reload.updated_at).to eq(updated_at)
    expect(conversation.messages).to be_empty
  end

  it 'alerts again when the sale gets stuck in another stage and when it returns to the first one' do
    sale = create_sale
    run
    Opportunities::MoveService.new(opportunity: sale, stage: other_stage, reason: 'manual', actor_type: 'system').perform
    run
    expect(alerts.count).to eq(1)

    travel 49.hours
    2.times { run }
    expect(alerts.pluck(:meta).last).to eq('days' => 2, 'stage' => 'Interesado')

    travel 1.minute
    Opportunities::MoveService.new(opportunity: sale, stage: stage, reason: 'manual', actor_type: 'system').perform
    travel 121.hours
    2.times { run }
    expect(alerts.count).to eq(3)
  end

  it 'tells the administrators when there is no owner' do
    create_sale(assignee: nil)
    run
    expect(alerts.map(&:user)).to eq([admin])
  end

  it 'tells the administrators, and not the owner, when the owner cannot see the sale' do
    create_sale(assignee: outsider)
    run
    expect(alerts.map(&:user)).to eq([admin])
  end

  it 'waits for the limit and ignores closed sales' do
    sale = create_sale(stage_entered_at: 5.days.ago + 1.hour)
    run
    expect(alerts).to be_empty

    travel 2.hours
    Opportunities::MoveService.new(opportunity: sale, stage: create(:pipeline_stage, :won, account: account),
                                   reason: 'won', actor_type: 'system').perform
    run
    expect(alerts).to be_empty
  end

  it 'cancels the alert of a sale moved, closed or deleted after it was selected' do
    sale = create_sale
    selected = Opportunity.find(sale.id)
    Opportunities::MoveService.new(opportunity: sale, stage: other_stage, reason: 'manual', actor_type: 'system').perform
    Opportunities::StaleAlertService.new(opportunity: selected).perform

    sale.destroy!
    Opportunities::StaleAlertService.new(opportunity: selected).perform
    expect(alerts).to be_empty
  end

  it 'does not flood when the alert is switched on, lowered or the account gets Sales back' do
    sale = create_sale
    stage.update!(stale_after_days: nil)
    stage.update!(stale_after_days: 5)
    run
    stage.update!(stale_after_days: 3)
    run
    expect(alerts).to be_empty
    expect(sale.reload).to be_stale

    account.disable_features!('sales_pipeline')
    waiting = create(:opportunity, account: account, pipeline_stage: other_stage, assignee: admin, stage_entered_at: 1.day.ago)
    travel 10.days
    run
    account.enable_features!('sales_pipeline')
    run
    expect(waiting.reload).to be_stale
    expect(alerts).to be_empty
  end

  it 'still alerts a sale that reaches a limit set after it entered the stage' do
    create_sale(stage_entered_at: 2.days.ago)
    stage.update!(stale_after_days: 3)
    run
    expect(alerts).to be_empty

    travel 25.hours
    run
    expect(alerts.count).to eq(1)
  end

  it 'does not alert sales that became stale during a short interruption of Sales' do
    waiting = create_sale(stage_entered_at: 5.days.ago + 1.hour)
    account.disable_features!('sales_pipeline')
    travel 2.hours
    account.enable_features!('sales_pipeline')
    run

    expect(waiting.reload).to be_stale
    expect(alerts).to be_empty

    create(:opportunity, account: account, pipeline_stage: stage, assignee: admin, stage_entered_at: 5.days.ago + 1.hour)
    travel 2.hours
    run
    expect(alerts.count).to eq(1)
  end

  it 'keeps the limit date when only the name of the stage changes' do
    expect { stage.update!(name: 'Propuesta') }.not_to(change { stage.reload.stale_alerts_since })
  end

  it 'only runs for active accounts with Sales' do
    create_sale
    account.update!(status: :suspended)
    run
    account.update!(status: :active)
    account.disable_features!('sales_pipeline')
    run
    expect(alerts).to be_empty
    expect { Opportunities::StaleAlertsSchedulerJob.perform_now }.not_to have_enqueued_job(described_class)

    account.enable_features!('sales_pipeline')
    expect { Opportunities::StaleAlertsSchedulerJob.perform_now }.to have_enqueued_job(described_class).with(account.id)
  end

  it 'defaults the bell to on and the email to off' do
    setting = owner.notification_settings.find_by!(account: account)
    expect(setting).to be_push_opportunity_stale
    expect(setting).not_to be_email_opportunity_stale
  end
end
