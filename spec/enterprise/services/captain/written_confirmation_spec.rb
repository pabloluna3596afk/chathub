require 'rails_helper'

RSpec.describe Captain::WrittenConfirmation do
  let(:time) { Time.find_zone('America/Guayaquil').local(2030, 1, 17, 15, 0) }
  let(:today) { Date.new(2030, 1, 14) }

  def yes?(text, at: time) = described_class.plain_yes?(text, time: at, today: today, locale: 'es')

  it 'accepts a plain yes, alone or naming the proposed time' do
    ['Sí', 'si', 'dale', 'Perfecto', 'de acuerdo', 'Sí, confirmo', 'Sí, confirmo el jueves 17 a las 15:00', 'ok el jueves', 'sí, 17 de enero',
     'Sí, a las 3 pm', 'dale, a las tres', 'yes, Thursday at 3pm', 'Sí, jue 17/01 15:00', 'sí, el 17', 'no hay problema, sí'].each do |text|
      expect(yes?(text)).to be(true), text
    end
  end

  it 'rejects other hours, other days, conditions, questions and anything that is not a yes' do
    ['Sí, pero a las 16:00', 'sí, a las 4', 'sí, mejor el viernes', 'sí, el viernes', 'Sí, el 18', 'sí, 18 de enero', 'Sí, pasado mañana', 'sí, hoy',
     'Sí, la próxima semana', 'Sí, a las 3 am', 'Sí, a las 15:30', 'No', 'no, gracias', 'Hola', 'gracias', 'Sí ¿cuánto cuesta?', 'sí pero más tarde',
     'Sí, por la mañana', 'sí 2 personas', 'Sí, a las cuatro', ''].each do |text|
      expect(yes?(text)).to be(false), text
    end
  end

  it 'accepts the colloquial ways of saying yes' do
    ['de una', 'ya', 'hágale', 'sip', 'simón', 'está bien', 'bien', 'sí porfa', 'póngame', '👍', '✅', '👌', 'va', 'sale', 'obvio', 'yes please',
     'yup', 'Sí 👍', 'dale, de una'].each do |text|
      expect(yes?(text)).to be(true), text
    end
  end

  it 'keeps refusing negations and changes next to the colloquial words' do
    ['ya no', 'no, ya', 'bien, pero a las 16:00', 'va, mejor el viernes', 'sale pero otro día', 'obvio no', 'no, sip', '👍 pero a las 4',
     'ya, ¿cuánto cuesta?', 'no va', 'sale, a las 16:00', 'bien otro día'].each do |text|
      expect(yes?(text)).to be(false), text
    end
  end

  describe '.fits?' do
    def fits?(text) = described_class.fits?(text, time: time, today: today, locale: 'es')

    it 'lets the customer agree in their own words when the exact time was already read' do
      ['Perfecto, nos vemos', 'Ahí estaré', 'Sí, ¿dónde queda?', 'Sim, pode ser', 'Me queda bien', 'sí, mi cédula es 0912345678',
       'gracias, hasta el jueves',
       'sí, somos 2 personas', '👍'].each do |text|
        expect(fits?(text)).to be(true), text
      end
    end

    it 'refuses a rejection, another time, a condition or only a question' do
      ['No', 'Mejor otro día', 'Sí, pero a las 16:00', 'sí, a las cuatro', 'sí, el viernes', 'sí, la próxima semana', '¿Cuánto cuesta?', 'espera',
       'ya no', 'sí pero más tarde', 'cancela', ''].each do |text|
        expect(fits?(text)).to be(false), text
      end
    end
  end

  it 'reads tomorrow and the part of the day against the proposed time' do
    tomorrow = Time.find_zone('America/Guayaquil').local(2030, 1, 15, 9, 0)

    expect(yes?('Sí, mañana a las 9', at: tomorrow)).to be(true)
    expect(yes?('Sí, mañana por la mañana', at: tomorrow)).to be(true)
    expect(yes?('Sí, mañana por la tarde', at: tomorrow)).to be(false)
  end

  it 'refuses a long message' do
    expect(yes?("Sí #{'muy bien ' * 30}")).to be(false)
  end
end
