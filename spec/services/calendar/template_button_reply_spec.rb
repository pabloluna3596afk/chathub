require 'rails_helper'

RSpec.shared_examples 'calendar template button replies' do |template_name|
  let(:account) { create(:account, locale: 'es') }
  let(:user) { create(:user, account: account, role: :administrator) }
  let(:contact) { create(:contact, account: account, name: 'Ana Pérez') }
  let(:connection) do
    CalendarConnection.create!(
      account: account, provider: 'google', email: 'agenda@example.com', refresh_token: 'refresh',
      access_token: 'access', access_token_expires_at: 1.hour.from_now, connected_by: user
    )
  end
  let(:channel) do
    create(:channel_whatsapp, account: account, provider: 'whatsapp_cloud', sync_templates: false, validate_provider_config: false)
  end
  let(:conversation) { create(:conversation, account: account, inbox: channel.inbox, contact: contact) }
  let(:client) { instance_double(Integrations::GoogleCalendar::Client, delete_event: nil) }
  let(:start_at) { 2.days.from_now.change(usec: 0) }
  let(:appointment) { create_appointment('Consulta', start_at) }
  let!(:notice) { template_message(appointment, name: template_name) }

  def create_appointment(summary, start, status: 'pending_confirmation')
    CalendarEvent.create!(
      account: account, calendar_connection: connection, external_calendar_id: 'cal-1', google_event_id: "g-#{SecureRandom.hex(4)}",
      summary: summary, start_at: start, end_at: start + 30.minutes, conversation: conversation, contact: contact,
      created_by: user, appointment_status: status
    )
  end

  def template_message(event, name: Calendar::ActivationKit::TEMPLATE_NAME)
    conversation.messages.create!(
      account: account, inbox: channel.inbox, message_type: :outgoing, content: 'Hola', source_id: "wamid-#{SecureRandom.hex(3)}",
      additional_attributes: { 'template_params' => { 'name' => name }, 'calendar_event_id' => event.id }
    )
  end

  def tap_button(label, reply_to: notice)
    attrs = reply_to ? { 'in_reply_to' => reply_to.id } : {}
    conversation.messages.create!(
      account: account, inbox: channel.inbox, message_type: :incoming, content: label, sender: contact, content_attributes: attrs
    )
  end

  def activity_texts
    conversation.messages.activity.order(:id).pluck(:content)
  end

  before do
    allow(Integrations::GoogleCalendar::Client).to receive(:new).and_return(client)
  end

  it 'uses the sent action snapshot after a resource is renamed, replaced or removed' do
    notice.update!(
      additional_attributes: notice.additional_attributes.merge('template_params' => { 'name' => 'confirmacion_v2' }),
      content_attributes: { 'calendar_template_resource' => {
        'resource_id' => 123, 'version' => 'sent-version', 'function' => 'confirmation', 'actions' => { 'Asistiré' => 'confirm' }
      } }
    )
    incoming = tap_button('Asistiré')
    described_class.new(incoming).perform
    expect(appointment.reload.appointment_status).to eq('confirmed')
  end

  it 'finds the most recent versioned notice without reply context' do
    notice.update!(
      additional_attributes: notice.additional_attributes.merge('template_params' => { 'name' => 'confirmacion_v2' }),
      content_attributes: { 'calendar_template_resource' => {
        'function' => 'confirmation', 'actions' => { 'Confirmar' => 'confirm' }
      } }
    )
    incoming = tap_button('Confirmar', reply_to: nil)
    described_class.new(incoming).perform
    expect(appointment.reload.appointment_status).to eq('confirmed')
  end

  %w[customer_confirmed customer_cancelled customer_cancel_failed customer_reschedule_requested answer_ignored_past
     answer_ignored_cancelled].each do |key|
    it "stores the literal contact and appointment names for #{key}" do
      described_class.new(tap_button('Confirmar')).send(:say, key, appointment)

      message = conversation.messages.activity.last
      names = message.content_attributes.dig('activity', 'names')
      expect(names).to eq([contact.name, appointment.summary])
      names.each { |name| expect(message.content).to include(name) }
    end
  end

  %w[Confirmar Cancelar].product([false, true]).each do |answer, back_to_original|
    it "CAL-04 ignores legacy #{answer} after a move, round trip=#{back_to_original}" do
      old_start = appointment.start_at
      appointment.update!(start_at: old_start + 1.day, end_at: old_start + 1.day + 30.minutes)
      appointment.activities.create!(account: account, action: 'updated', details: { start_at: [old_start, appointment.start_at] })
      if back_to_original
        appointment.update!(start_at: old_start, end_at: old_start + 30.minutes)
        appointment.activities.create!(account: account, action: 'updated', details: { start_at: [old_start + 1.day, old_start] })
      end
      account.update!(locale: 'en')
      incoming = tap_button(answer)
      2.times { described_class.new(incoming).perform }

      expect(appointment.reload.appointment_status).to eq('pending_confirmation')
      expect(client).not_to have_received(:delete_event)
      expect(activity_texts.last).to include('earlier time')
      expect(activity_texts.size).to eq(1)
    end
  end

  it 'CAL-04 accepts a legacy notice created after the latest historical move' do
    previous = appointment.start_at
    appointment.update!(start_at: previous + 1.day, end_at: previous + 1.day + 30.minutes)
    appointment.activities.create!(account: account, action: 'updated', details: { start_at: [previous, appointment.start_at] })
    travel_to(2.seconds.from_now) do
      current_notice = template_message(appointment, name: template_name)
      described_class.new(tap_button('Confirmar', reply_to: current_notice)).perform
    end
    expect(appointment.reload.appointment_status).to eq('confirmed')
  end

  it 'CAL-04 reports an obsolete reply even if that button had already confirmed the earlier occurrence' do
    described_class.new(tap_button('Confirmar')).perform
    previous = appointment.start_at
    appointment.reload.update!(start_at: previous + 1.day, end_at: previous + 1.day + 30.minutes, appointment_status: 'pending_confirmation')
    appointment.activities.create!(account: account, action: 'updated', details: { start_at: [previous, appointment.start_at] })
    account.update!(locale: 'en')
    2.times { described_class.new(tap_button('Confirmar')).perform }
    expect(appointment.reload.appointment_status).to eq('pending_confirmation')
    expect(activity_texts.last).to include('earlier time')
    expect(activity_texts.size).to eq(2)
  end

  it 'CAL-05 pauses cancellation before creating a Google client, then resumes after reconnecting' do
    connection.update!(is_active: false, access_token_expires_at: 1.hour.ago)
    stub_request(:post, 'https://oauth2.googleapis.com/token').to_return(
      status: 200, body: { access_token: 'refreshed', expires_in: 3600 }.to_json, headers: { 'Content-Type' => 'application/json' }
    )
    incoming = tap_button('Cancelar')
    described_class.new(incoming).perform
    expect(Integrations::GoogleCalendar::Client).not_to have_received(:new)
    expect(client).not_to have_received(:delete_event)
    expect(appointment.reload.discarded?).to be(false)
    expect(notice.reload.additional_attributes['customer_answer']).to be_nil
    paused_notice = I18n.t(
      'conversations.activity.calendar.customer_cancel_paused',
      locale: account.locale, contact_name: contact.name, event_title: appointment.summary
    )
    expect(activity_texts.last).to eq(paused_notice)
    connection.update!(is_active: true, access_token_expires_at: 1.hour.from_now)
    described_class.new(incoming).perform
    expect(appointment.reload.discarded?).to be(true)
  end

  describe 'Confirmar' do
    it 'confirms the appointment, keeps the history and tells the team' do
      described_class.new(tap_button('Confirmar')).perform

      expect(appointment.reload.appointment_status).to eq('confirmed')
      activity = appointment.activities.last
      expect(activity).to have_attributes(action: 'updated', user: nil)
      expect(activity.details).to include('appointment_status' => %w[pending_confirmation confirmed], 'source' => 'customer')
      expect(activity_texts.last).to eq('Ana Pérez confirmó la cita "Consulta" con el botón de la plantilla')
    end

    it 'understands the English label in an English account' do
      account.update!(locale: 'en')

      described_class.new(tap_button('Confirm')).perform

      expect(appointment.reload.appointment_status).to eq('confirmed')
      expect(activity_texts.last).to eq('Ana Pérez confirmed the appointment "Consulta" with the template button')
    end

    it 'does nothing new when the customer taps it twice' do
      2.times { described_class.new(tap_button('Confirmar')).perform }

      expect(appointment.activities.count).to eq(1)
      expect(activity_texts.size).to eq(1)
    end
  end

  describe 'Cancelar' do
    it 'processes a changed choice and still deduplicates the repeated answer' do
      described_class.new(tap_button('Confirmar')).perform
      changed = tap_button('Cancelar')
      changed.update!(content_attributes: changed.content_attributes.merge(
        'button_choice_changed' => true, 'previous_button_choice' => 'Confirmar'
      ))

      2.times { described_class.new(changed).perform }

      expect(appointment.reload.appointment_status).to eq('cancelled')
      expect(notice.reload.additional_attributes['customer_answer']).to eq('cancel')
      expect(client).to have_received(:delete_event).once
      expect(activity_texts.size).to eq(2)
    end

    it 'cancels the appointment in Google and locally, and tells the team' do
      described_class.new(tap_button('Cancelar')).perform

      expect(client).to have_received(:delete_event).with(calendar_id: 'cal-1', event_id: appointment.google_event_id, etag: nil)
      expect(appointment.reload).to have_attributes(appointment_status: 'cancelled', idempotency_key: nil)
      expect(appointment.deleted_at).to be_present
      expect(appointment.activities.last).to have_attributes(action: 'deleted', user: nil)
      expect(activity_texts.last).to eq('Ana Pérez canceló la cita "Consulta" con el botón de la plantilla')
    end

    it 'understands the English label' do
      account.update!(locale: 'en')

      described_class.new(tap_button('Cancel')).perform

      expect(appointment.reload.appointment_status).to eq('cancelled')
    end

    it 'treats an event already gone from Google as cancelled' do
      allow(client).to receive(:delete_event).and_raise(Integrations::GoogleCalendar::Client::Error.new('gone', code: 404))

      described_class.new(tap_button('Cancelar')).perform

      expect(appointment.reload.appointment_status).to eq('cancelled')
    end

    it 'leaves the appointment untouched, and the answer open, when Google fails' do
      allow(client).to receive(:delete_event).and_raise(Integrations::GoogleCalendar::Client::Error.new('boom', code: 500))

      described_class.new(tap_button('Cancelar')).perform

      expect(appointment.reload.appointment_status).to eq('pending_confirmation')
      expect(activity_texts.last).to include('no se pudo cancelar en Google')
      expect(notice.reload.additional_attributes).not_to have_key('customer_answer')
    end
  end

  describe 'Reagendar' do
    it 'does not touch the appointment and asks the team for a new time once' do
      2.times { described_class.new(tap_button('Reagendar')).perform }

      expect(appointment.reload.appointment_status).to eq('pending_confirmation')
      expect(activity_texts).to eq(['Ana Pérez pidió reagendar la cita "Consulta". Propón una nueva hora'])
    end

    it 'understands the English label' do
      account.update!(locale: 'en')

      described_class.new(tap_button('Reschedule')).perform

      expect(activity_texts.last).to include('asked to reschedule')
    end
  end

  describe 'appointments that no longer apply' do
    it 'does not change an appointment that already took place and says so' do
      appointment.update!(start_at: 1.day.ago, end_at: 1.day.ago + 30.minutes)

      described_class.new(tap_button('Confirmar')).perform

      expect(appointment.reload.appointment_status).to eq('pending_confirmation')
      expect(activity_texts.last).to include('la cita ya pasó y no se cambió')
    end

    it 'does not change a cancelled appointment and says so' do
      appointment.update!(appointment_status: 'cancelled', deleted_at: Time.current)

      described_class.new(tap_button('Confirmar')).perform

      expect(appointment.reload.appointment_status).to eq('cancelled')
      expect(activity_texts.last).to include('ya estaba cancelada')
    end
  end

  describe 'which appointment' do
    let(:later_appointment) { create_appointment('Control', start_at + 1.day) }

    before { template_message(later_appointment, name: template_name) }

    it 'answers the appointment of the message the button belongs to' do
      described_class.new(tap_button('Confirmar', reply_to: notice)).perform

      expect(appointment.reload.appointment_status).to eq('confirmed')
      expect(later_appointment.reload.appointment_status).to eq('pending_confirmation')
    end

    it 'answers the latest template sent when Meta gives no context' do
      described_class.new(tap_button('Confirmar', reply_to: nil)).perform

      expect(later_appointment.reload.appointment_status).to eq('confirmed')
      expect(appointment.reload.appointment_status).to eq('pending_confirmation')
    end

    it 'selects the latest reminder without context and ignores a newer cancellation notice' do
      template_message(later_appointment, name: 'cita_recordatorio')
      template_message(appointment, name: 'cita_cancelacion')
      described_class.new(tap_button('Confirmar', reply_to: nil)).perform
      expect(later_appointment.reload.appointment_status).to eq('confirmed')
      expect(appointment.reload.appointment_status).to eq('pending_confirmation')
    end

    it 'ignores a button replying to a message that is not our template' do
      other = template_message(appointment, name: 'otra_plantilla')

      described_class.new(tap_button('Confirmar', reply_to: other)).perform

      expect(appointment.reload.appointment_status).to eq('pending_confirmation')
      expect(activity_texts).to be_empty
    end

    it 'ignores cancellation notices because they have no quick reply buttons' do
      cancellation = template_message(appointment, name: Calendar::ActivationKit::CANCEL_TEMPLATE_NAME)
      described_class.new(tap_button('Confirmar', reply_to: cancellation)).perform
      expect(appointment.reload.appointment_status).to eq('pending_confirmation')
      expect(activity_texts).to be_empty
    end

    it 'does not fall back to the latest appointment when the external quote is unresolved' do
      incoming = conversation.messages.create!(
        account: account, inbox: channel.inbox, message_type: :incoming, content: 'Confirmar',
        content_attributes: { 'in_reply_to_external_id' => 'wamid.ANOTHER_CONVERSATION' }
      )

      described_class.new(incoming).perform

      expect(incoming.reload.content_attributes).to include(
        'in_reply_to' => nil, 'in_reply_to_external_id' => 'wamid.ANOTHER_CONVERSATION'
      )
      expect(appointment.reload.appointment_status).to eq('pending_confirmation')
      expect(activity_texts).to be_empty
    end

    it 'ignores a button replying to a regular message' do
      regular = conversation.messages.create!(account: account, inbox: channel.inbox, message_type: :outgoing, content: 'Hola')

      described_class.new(tap_button('Confirmar', reply_to: regular)).perform

      expect(appointment.reload.appointment_status).to eq('pending_confirmation')
    end

    it 'does not act on the appointment of another conversation' do
      other_conversation = create(:conversation, account: account, inbox: channel.inbox, contact: create(:contact, account: account))
      foreign = template_message(appointment)
      foreign.update_columns(conversation_id: other_conversation.id) # rubocop:disable Rails/SkipsModelValidations
      reply = other_conversation.messages.create!(
        account: account, inbox: channel.inbox, message_type: :incoming, content: 'Confirmar',
        content_attributes: { 'in_reply_to' => foreign.id }
      )

      described_class.new(reply).perform

      expect(appointment.reload.appointment_status).to eq('pending_confirmation')
    end
  end

  describe 'buttons that are not an answer' do
    it 'ignores other texts' do
      described_class.new(tap_button('Gracias')).perform

      expect(appointment.reload.appointment_status).to eq('pending_confirmation')
      expect(activity_texts).to be_empty
    end
  end

  describe 'failures' do
    it 'never raises into the processing of the incoming message' do
      allow(CalendarEvent).to receive(:find_by).and_raise(ActiveRecord::StatementInvalid)

      expect { described_class.new(tap_button('Confirmar')).perform }.not_to raise_error
    end
  end
end

RSpec.describe Calendar::TemplateButtonReply do
  %w[cita_confirmacion cita_recordatorio].each do |template_name|
    context "with #{template_name}" do
      it_behaves_like 'calendar template button replies', template_name
    end
  end
end
