require 'rails_helper'

RSpec.describe Integrations::GoogleCalendar::CustomerNotice do
  let(:account) { create(:account, locale: 'es') }
  let(:user) { create(:user, account: account, role: :administrator) }
  let(:connection) { create(:calendar_connection, account: account) }
  let(:channel) do
    create(:channel_whatsapp, account: account, provider: 'whatsapp_cloud', sync_templates: false, validate_provider_config: false,
                              provider_config: { 'business_account_id' => 'waba-1' }, message_templates: templates)
  end
  let(:templates) do
    definition = Calendar::TemplateDefinitions.definition(:reschedule, 'es')
    [{ 'id' => 'changed-es', 'name' => 'cita_cambio', 'language' => 'es', 'status' => 'APPROVED', 'category' => 'UTILITY',
       'parameter_format' => 'NAMED',
       'components' => [{ 'type' => 'BODY', 'text' => definition[:body] },
                        { 'type' => 'BUTTONS', 'buttons' => definition[:buttons].map { |text| { 'type' => 'QUICK_REPLY', 'text' => text } } }] }]
  end
  let(:conversation) { create(:conversation, account: account, inbox: channel.inbox) }
  let(:event) do
    connection.calendar_events.create!(account: account, external_calendar_id: 'main', google_event_id: 'moved', summary: 'Consulta con Dr. León',
                                       start_at: 2.days.from_now.change(hour: 10), end_at: 2.days.from_now.change(hour: 10, min: 30),
                                       conversation: conversation, contact: conversation.contact, appointment_status: 'pending_confirmation')
  end
  let(:notice) do
    described_class.new(conversation: conversation, record: event, timezone: 'America/Guayaquil', sender: user,
                        reason: :reschedule)
  end

  before do
    allow(conversation).to receive(:can_reply?).and_return(false)
    Calendar::TemplateResources.new(account: account, function: 'reschedule', language: 'es', channel: channel)
                               .link!(template_name: 'cita_cambio', remote_template_id: 'changed-es')
  end

  it 'uses the approved fourth template outside the window with the same four named values and buttons' do
    expect(notice.deliver!).to be(true)
    message = conversation.messages.outgoing.sole
    expect(message.additional_attributes.dig('template_params', 'name')).to eq('cita_cambio')
    expect(message.additional_attributes.dig('template_params', 'processed_params', 'body').keys).to match_array(%w[nombre cita fecha hora])
    expect(message.content).to include('Consulta con Dr. León', 'cambió. Ahora es el', '¿Te queda bien?')
    expect(message.content_attributes.dig('calendar_template_resource', 'actions')).to eq(
      'Confirmar' => 'confirm', 'Reagendar' => 'reschedule', 'Cancelar' => 'cancel'
    )
  end

  it 'sends no unapproved template when the window is closed' do
    channel.update!(message_templates: templates.map { |template| template.merge('status' => 'PENDING') })
    expect(notice.deliver!).to be(false)
    expect(conversation.messages.outgoing).to be_empty
  end

  it 'keeps the normal reschedule message within the messaging window, even without a template' do
    allow(conversation).to receive(:can_reply?).and_return(true)
    channel.update!(message_templates: [])
    expect(notice.deliver!).to be(true)
    message = conversation.messages.outgoing.sole
    expect(message.additional_attributes['template_params']).to be_nil
    label = event.start_at.in_time_zone('America/Guayaquil').strftime('%d/%m/%Y %H:%M')
    body = I18n.t('integration_apps.calendars.customer_rescheduled_message', locale: 'es', title: event.summary, start_at: label)
    expect(message.content).to include(body)
  end

  it 'expires old buttons and confirms only the new occurrence after moving' do
    notice.deliver!
    old = conversation.messages.outgoing.sole
    previous = event.start_at
    event.update!(start_at: previous + 1.day, end_at: event.end_at + 1.day)
    event.activities.create!(account: account, action: 'updated', details: { start_at: [previous.iso8601, event.start_at.iso8601] })
    expect(notice.deliver!).to be(true)
    current = conversation.messages.outgoing.order(:id).last
    expect(Calendar::NoticeOccurrence.current?(old, event)).to be(false)
    expect(Calendar::NoticeOccurrence.current?(current, event)).to be(true)
    reply = conversation.messages.create!(account: account, inbox: channel.inbox, content: 'Confirmar', message_type: :incoming,
                                          content_attributes: { in_reply_to: current.id, in_reply_to_external_id: 'provider-id' })
    Calendar::TemplateButtonReply.new(reply).perform
    expect(event.reload.appointment_status).to eq('confirmed')
  end

  it 'defines the exact approved Spanish copy and matching English buttons' do
    expect(Calendar::TemplateDefinitions.definition(:reschedule, 'es')[:body]).to eq(
      'Hola {{nombre}}, tu cita "{{cita}}" cambió. Ahora es el {{fecha}} a las {{hora}}. ¿Te queda bien?'
    )
    expect(Calendar::TemplateDefinitions.definition(:reschedule, 'en')[:buttons]).to eq(%w[Confirm Reschedule Cancel])
  end
end
