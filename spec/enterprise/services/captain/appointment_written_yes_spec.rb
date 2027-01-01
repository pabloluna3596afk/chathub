require 'rails_helper'

# A customer who types "Sí" instead of tapping the confirmation button still books (or moves) the proposed time, and only then.
# rubocop:disable RSpec/SpecFilePathFormat
RSpec.describe Captain::AppointmentProposal, '.confirmed_by_text' do
  include_context 'with a typed yes conversation'

  def prompt_pending(message)
    state = { conversation: { id: conversation.id, inbox_id: inbox.id }, responding_to_message_id: message.id }
    assistant.send(:conversation_prompt_context, state).dig(:appointments, 'pending')
  end

  def typed_yes_books(context, start_value: 'Sí')
    book.perform(context, start: start_value, customer_confirmed: true)
  end

  describe 'booking' do
    ['Sí', 'dale', 'Sí, confirmo el martes 15 a las 10:00', 'ok, a las 10', 'Yes please', 'Sí, el 15/01 a las 10h'].each do |reply|
      it "books the proposed time when the customer types #{reply.inspect}" do
        context = proposal_then_customer_says(reply)

        expect(typed_yes_books(context, start_value: reply)).to include('Agendada')
        expect(CalendarEvent.where(contact: contact).pluck(:start_at)).to eq([Time.iso8601(start)])
      end
    end

    ['Sí, pero a las 16:00', 'sí, mejor el miércoles', 'Sí, pasado mañana', 'Sí, a las 11', 'Sí ¿tiene costo?', 'No', 'Hola', 'sí, el 16/01',
     'Sí, por la tarde', 'yes but later', 'Sí, pero otro día'].each do |reply|
      it "does not book when the customer types #{reply.inspect}" do
        context = proposal_then_customer_says(reply)

        expect(typed_yes_books(context, start_value: reply)).to include('venció')
        expect(CalendarEvent.where(contact: contact)).to be_empty
      end
    end

    it 'does not book another ISO time than the one proposed (the passed start is not proof of a yes)' do
      context = proposal_then_customer_says('Sí')

      expect(book.perform(context, start: '2030-01-15T11:00:00-05:00', customer_confirmed: true)).to include('propose_appointment')
      expect(CalendarEvent.where(contact: contact)).to be_empty
    end

    it 'books the proposed time when the model passes its ISO start after a typed yes' do
      context = proposal_then_customer_says('Sí')

      expect(book.perform(context, start: start, customer_confirmed: true)).to include('Agendada')
    end

    it 'does not book without customer_confirmed' do
      context = proposal_then_customer_says('Sí')

      expect(book.perform(context, start: 'Sí', customer_confirmed: false)).to include('Aún no se agendó')
      expect(CalendarEvent.where(contact: contact)).to be_empty
    end

    it 'does not book when Captain said something else after the proposal (another question)' do
      proposal_then_customer_says('No, gracias')
      conversation.messages.create!(message_type: :outgoing, content: '¿Quieres que revise otro día?', account: account, inbox: inbox,
                                    sender: assistant)
      context = context_for(say('Sí'))

      expect(typed_yes_books(context)).to include('venció')
      expect(CalendarEvent.where(contact: contact)).to be_empty
    end

    it 'does not book when the reply that followed the proposal did not carry its buttons' do
      context = proposal_then_customer_says('Sí', with_buttons: false)

      expect(typed_yes_books(context)).to include('venció')
    end

    it 'does not book a proposal once Captain offered other times' do
      context = proposal_then_customer_says('Sí')
      Captain::Tools::CheckAvailabilityTool.new(assistant).perform(context, from_date: '2030-01-16', to_date: '2030-01-16')

      expect(typed_yes_books(context)).to include('venció')
    end

    it 'does not book for another customer of the conversation' do
      context = proposal_then_customer_says('Sí')
      conversation.update!(contact: create(:contact, account: account, name: 'Otra', email: 'otra@example.com'))

      expect(typed_yes_books(context)).to include('venció')
    end

    it 'does not use a proposal that was a move for a booking' do
      own = local_event(google_event_id: 'own-1', contact: contact, conversation: conversation, booking_source: 'ai')
      context = proposal_then_customer_says('Sí', event_id: own.google_event_id)

      expect(typed_yes_books(context)).to include('venció')
    end

    it 'does not use it when the customer wrote twice, the first message naming another time' do
      asked = say('Quiero una cita')
      propose.perform(context_for(asked), start: start)
      conversation.messages.create!(message_type: :outgoing, content: '¿Te reservo?', account: account, inbox: inbox, sender: assistant)
      say('Mejor a las 16:00')
      context = context_for(say('Sí'))

      expect(typed_yes_books(context)).to include('venció')
    end

    it 'still refuses a time that is no longer free' do
      context = proposal_then_customer_says('Sí')
      local_event(google_event_id: 'taken', start_at: Time.iso8601(start), end_at: Time.iso8601(start) + 30.minutes)
      busy_until = '2030-01-15T10:30:00-05:00'
      allow(client).to receive(:list_events).and_return([{ 'id' => 'taken', 'status' => 'confirmed', 'summary' => 'x',
                                                           'start' => { 'dateTime' => start }, 'end' => { 'dateTime' => busy_until } }])

      expect(typed_yes_books(context)).not_to include('Agendada')
    end

    context 'when the channel has no buttons (numbered text)' do
      let(:buttons) { false }

      it 'books on a typed yes' do
        context = proposal_then_customer_says('Sí')

        expect(typed_yes_books(context)).to include('Agendada')
      end

      it 'does not book when the customer changes the hour' do
        context = proposal_then_customer_says('Sí, pero a las 16:00')

        expect(typed_yes_books(context)).to include('venció')
      end
    end

    it 'tells the model what is pending only while the reply answers the proposal' do
      asked = say('Quiero una cita')
      propose.perform(context_for(asked), start: start)
      conversation.messages.create!(message_type: :outgoing, content: '¿Te reservo?', account: account, inbox: inbox, sender: assistant,
                                    content_type: :input_select,
                                    content_attributes: { items: Captain::QuickReplies.take(conversation, responding_to: asked.id) })
      reply = say('Sí')

      pending = prompt_pending(reply)
      expect(pending).to include('kind' => 'book', 'start' => start, 'when' => 'martes 15 de enero, 10:00')

      conversation.messages.create!(message_type: :outgoing, content: 'Listo', account: account, inbox: inbox, sender: assistant)
      later = say('Otra cosa')
      none = prompt_pending(later)
      expect(none).to be_nil
    end
  end

  describe 'moving an appointment' do
    let!(:own) { local_event(google_event_id: 'own-1', contact: contact, conversation: conversation, booking_source: 'ai') }
    let(:move) { Captain::Tools::RescheduleAppointmentTool.new(assistant) }
    let(:new_time) { '2030-01-15T11:00:00-05:00' }

    it 'moves it on a typed yes, even when the model passes the customer words as the appointment id' do
      context = proposal_then_customer_says('Sí, cámbiala', time: new_time, event_id: own.google_event_id)

      result = move.perform(context, new_start: 'Sí, cámbiala', event_id: 'Sí', customer_confirmed: true)

      expect(result).not_to include('venció')
      expect(own.reload.start_at).to eq(Time.iso8601(new_time))
    end

    it 'does not move it when the customer names another hour' do
      context = proposal_then_customer_says('Sí, pero a las 15:00', time: new_time, event_id: own.google_event_id)

      expect(move.perform(context, new_start: 'Sí, pero a las 15:00', event_id: own.google_event_id, customer_confirmed: true)).to include('venció')
      expect(own.reload.start_at).to eq(Time.iso8601('2030-01-15T10:00:00-05:00'))
    end

    it 'does not move another appointment of the customer' do
      other = local_event(google_event_id: 'own-2', contact: contact, conversation: conversation, booking_source: 'ai',
                          start_at: Time.zone.parse('2030-01-16T10:00:00-05:00'), end_at: Time.zone.parse('2030-01-16T10:30:00-05:00'))
      context = proposal_then_customer_says('Sí', time: new_time, event_id: own.google_event_id)

      expect(move.perform(context, new_start: 'Sí', event_id: other.google_event_id, customer_confirmed: true)).to include('propose_appointment')
      expect(other.reload.start_at).to eq(Time.iso8601('2030-01-16T10:00:00-05:00'))
    end

    it 'does not use a booking proposal to move' do
      context = proposal_then_customer_says('Sí')

      expect(move.perform(context, new_start: 'Sí', event_id: own.google_event_id, customer_confirmed: true)).to include('venció')
    end
  end

  describe 'after the appointment is booked' do
    it 'forgets the proposal, so the same yes cannot book a second time' do
      context = proposal_then_customer_says('Sí')
      typed_yes_books(context)

      expect(described_class.awaiting_answer(conversation, context.state[:responding_to_message_id])).to be_nil
    end
  end
end
# rubocop:enable RSpec/SpecFilePathFormat
