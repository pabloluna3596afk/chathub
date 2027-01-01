require 'rails_helper'

# book_appointment and reschedule_appointment only act on a time the customer agreed to, whatever start the model passes.
# rubocop:disable RSpec/DescribeMethod, RSpec/SpecFilePathFormat
RSpec.describe Captain::Tools::BookAppointmentTool, 'confirmation lock' do
  include_context 'with a typed yes conversation'

  let(:move) { Captain::Tools::RescheduleAppointmentTool.new(assistant) }
  let(:thursday) { '2030-01-17T15:00:00-05:00' }
  let(:other_day) { '2030-01-16T15:00:00-05:00' }

  def taps(text)
    context_for(say(text))
  end

  def book_with(context, time = start, **args)
    book.perform(context, start: time, customer_confirmed: true, **args)
  end

  def booked_times = CalendarEvent.where(contact: contact).pluck(:start_at)

  it 'does not book an ISO start nobody proposed' do
    context = taps('Quiero una cita')

    expect(book_with(context)).to include('propose_appointment')
    expect(booked_times).to be_empty
  end

  describe 'a time the customer turned down' do
    it 'is not booked by a later yes to other options, even when the model passes the old ISO start' do
      proposal_then_customer_says('Mejor otro día', time: thursday)
      asked = say('Mejor otro día')
      Captain::Tools::CheckAvailabilityTool.new(assistant).perform(context_for(asked), from_date: '2030-01-16', to_date: '2030-01-16')
      conversation.messages.create!(message_type: :outgoing, content: 'Tengo estas horas', account: account, inbox: inbox, sender: assistant)
      context = taps('Sí.')

      expect(book_with(context, thursday)).to include('propose_appointment')
      expect(booked_times).to be_empty
    end

    it 'is not booked when the customer changed the hour in the same message' do
      context = proposal_then_customer_says('Sí, pero a las 16:00', time: thursday)

      expect(book_with(context, thursday)).to include('propose_appointment')
      expect(booked_times).to be_empty
    end
  end

  describe 'the pending proposal' do
    it 'books the proposed time on a plain yes when the model passes its ISO start' do
      context = proposal_then_customer_says('Sí', time: thursday)

      expect(book_with(context, thursday)).to include('Agendada')
      expect(booked_times).to eq([Time.iso8601(thursday)])
    end

    it 'does not book another time than the proposed one' do
      context = proposal_then_customer_says('Sí', time: thursday)

      expect(book_with(context, other_day)).to include('propose_appointment')
      expect(booked_times).to be_empty
    end

    it 'does not book a different service or person than the proposed one' do
      context = proposal_then_customer_says('Sí', time: thursday)

      expect(book_with(context, thursday, calendar_service_id: 999)).to include('propose_appointment')
      expect(booked_times).to be_empty
    end

    it 'does not book twice with the same yes' do
      context = proposal_then_customer_says('Sí', time: thursday)
      book_with(context, thursday)

      expect(book_with(context, thursday)).to include('propose_appointment')
      expect(booked_times.size).to eq(1)
    end

    it 'does not take choosing a time from the list as the final yes' do
      asked = say('Quiero una cita')
      Captain::Tools::CheckAvailabilityTool.new(assistant).perform(context_for(asked), from_date: '2030-01-15', to_date: '2030-01-15')
      label = Captain::QuickReplies.take(conversation, responding_to: asked.id).first['value']

      expect(book_with(taps(label), label)).to include('propose_appointment')
      expect(booked_times).to be_empty
    end

    context 'when the channel has no buttons' do
      let(:buttons) { false }

      it 'books on a plain yes and refuses a changed hour' do
        expect(book_with(proposal_then_customer_says('Sí, mejor el viernes', time: thursday), thursday)).to include('propose_appointment')
        expect(book_with(proposal_then_customer_says('dale', time: thursday), thursday)).to include('Agendada')
      end
    end
  end

  describe 'a tapped confirmation button' do
    it 'books when it is the message being answered' do
      asked = say('Quiero una cita')
      propose.perform(context_for(asked), start: thursday)
      value = Captain::QuickReplies.take(conversation, responding_to: asked.id).first['value']

      expect(book_with(taps(value), value)).to include('Agendada')
    end

    it 'does not book from an old button text when the customer wrote something else' do
      asked = say('Quiero una cita')
      propose.perform(context_for(asked), start: thursday)
      value = Captain::QuickReplies.take(conversation, responding_to: asked.id).first['value']
      conversation.messages.create!(message_type: :outgoing, content: '¿Te reservo?', account: account, inbox: inbox, sender: assistant)

      expect(book_with(taps('Mejor otro día'), value)).to include('propose_appointment')
      expect(booked_times).to be_empty
    end
  end

  describe 'a missing contact detail after the yes' do
    def asks_for_phone_after_yes
      context = proposal_then_customer_says('Sí', time: thursday)
      contact.update!(phone_number: nil)
      asking = book_with(context, thursday)
      conversation.messages.create!(message_type: :outgoing, content: '¿Me das tu teléfono?', account: account, inbox: inbox, sender: assistant)
      asking
    end

    it 'keeps the time agreed while only the detail is missing' do
      expect(asks_for_phone_after_yes).to include('teléfono')

      context = taps('+593991234567')
      expect(book_with(context, thursday, phone: '+593991234567')).to include('Agendada')
      expect(booked_times).to eq([Time.iso8601(thursday)])
    end

    it 'does not keep it when the customer turns it down, or for another time' do
      asks_for_phone_after_yes
      expect(book_with(taps('+593991234567'), other_day, phone: '+593991234567')).to include('propose_appointment')

      expect(book_with(taps('Mejor otro día'), thursday, phone: '+593991234567')).to include('propose_appointment')
      expect(booked_times).to be_empty
    end

    it 'does not keep it once Captain proposes something else' do
      asks_for_phone_after_yes
      asked = say('Mejor el viernes')
      propose.perform(context_for(asked), start: other_day)

      expect(book_with(taps('+593991234567'), thursday, phone: '+593991234567')).to include('propose_appointment')
    end
  end

  describe 'moving an appointment' do
    let!(:own) { local_event(google_event_id: 'own-1', contact: contact, conversation: conversation, booking_source: 'ai') }
    let(:new_time) { '2030-01-15T11:00:00-05:00' }

    it 'moves on a typed yes even after appointment_list was called again in the confirming turn' do
      context = proposal_then_customer_says('Sí', time: new_time, event_id: own.google_event_id)
      Captain::Tools::AppointmentListTool.new(assistant).perform(context)

      expect(move.perform(context, new_start: new_time, event_id: own.google_event_id, customer_confirmed: true)).to include('Reprogramada')
      expect(own.reload.start_at).to eq(Time.iso8601(new_time))
    end

    it 'does not move to an ISO time nobody proposed, nor after a changed hour' do
      expect(move.perform(taps('Quiero moverla'), new_start: new_time, event_id: own.google_event_id, customer_confirmed: true))
        .to include('propose_appointment')
      context = proposal_then_customer_says('Sí, pero a las 16:00', time: new_time, event_id: own.google_event_id)

      expect(move.perform(context, new_start: new_time, event_id: own.google_event_id, customer_confirmed: true)).to include('propose_appointment')
      expect(own.reload.start_at).to eq(Time.iso8601('2030-01-15T10:00:00-05:00'))
    end
  end
end
# rubocop:enable RSpec/DescribeMethod, RSpec/SpecFilePathFormat
