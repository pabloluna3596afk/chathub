require 'rails_helper'

RSpec.describe Captain::Assistant::PromiseHandoff do
  let(:pattern) { described_class::PROMISE }

  def promises?(text) = I18n.transliterate(text.downcase).match?(pattern)

  it 'recognizes a promise that the team will confirm or contact the customer (es/en)' do
    [
      'Perfecto, el equipo te confirmará la disponibilidad en breve.',
      'Un asesor se pondrá en contacto contigo mañana.',
      'Nos pondremos en contacto para confirmar el precio.',
      'Alguien del equipo te llamará hoy.',
      'Our team will confirm your order shortly.',
      "Someone will get back to you tomorrow, we'll call you."
    ].each { |text| expect(promises?(text)).to be(true), text }
  end

  it 'leaves ordinary answers alone' do
    [
      'La revisión cuesta 25 dólares y dura una hora.',
      'Puedes llamarnos al horario de atención.',
      'Tu cita quedó confirmada para el martes 15 a las 10:00.',
      'We are open from 9 to 5, you can call us any time.',
      'Te confirmo: son 12 dólares.'
    ].each { |text| expect(promises?(text)).to be(false), text }
  end

  it 'keeps the useful part of the reply for the customer and drops only the promise' do
    service = Class.new { include Captain::Assistant::PromiseHandoff }.new
    response = { 'response' => 'La revisión cuesta 35 dólares. El equipo te confirmará la hora.' }

    expect(service.send(:kept_answer, response)).to eq('La revisión cuesta 35 dólares.')
    expect(service.send(:kept_answer, { 'response' => 'El equipo te confirmará la hora.' })).to be_nil
  end
end
