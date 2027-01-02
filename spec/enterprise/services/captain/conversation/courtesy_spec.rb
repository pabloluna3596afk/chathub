require 'rails_helper'

RSpec.describe Captain::Conversation::Courtesy do
  def courtesy?(text) = described_class.only?(described_class.normalize(text))

  it 'recognizes thanks, greetings and «anything else?» offers in Spanish and English' do
    ['Muchas gracias por su respuesta', 'Gracias, muy amable!', 'Perfecto, gracias', 'Thank you so much', 'Hola, buenas tardes'].each do |text|
      expect(courtesy?(text)).to be(true), text
    end
  end

  it 'does not take a question, a number or new data for courtesy' do
    ['Gracias, y cuánto cuesta?', 'Gracias, soy Ana', 'Gracias, a las 10', 'Quiero una cita'].each do |text|
      expect(courtesy?(text)).to be(false), text
    end
  end
end
