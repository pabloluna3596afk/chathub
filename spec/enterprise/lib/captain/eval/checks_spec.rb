require 'rails_helper'

RSpec.describe Captain::Eval::Checks do
  subject(:checks) { described_class.new(response: 'El horario del sábado es de 9:00 a 13:00. Gracias.', tools: ['faq_lookup'], handoff: false) }

  {
    'includes_any' => [%w[SÁBADO domingo], %w[lunes martes]],
    'includes_all' => [['SABADO', '13:00'], ['sábado', '18:00']],
    'excludes' => [%w[domingo lunes], %w[sabado]],
    'max_chars' => [100, 5],
    'excludes_pattern' => [['domingo.*abierto'], ['s[aá]bado.*13:00']],
    'tool_called' => %w[faq_lookup handoff],
    'tool_not_called' => %w[handoff faq_lookup],
    'handoff' => [false, true],
    'language' => %w[es en]
  }.each do |name, (valid, invalid)|
    it "passes #{name} with matching input" do
      expect(checks.perform(name => valid).sole[:passed]).to be true
    end

    it "fails #{name} with nonmatching input and gives a reason" do
      result = checks.perform(name => invalid).sole
      expect(result[:passed]).to be false
      expect(result[:reason]).to include(name)
    end
  end

  it 'recognizes English with the local vocabulary' do
    english = described_class.new(response: 'Our shop is open on Saturday. How can we help you?', tools: [], handoff: false)
    expect(english.language('en')).to be true
    expect(english.language('es')).to be false
  end

  it 'fails an ambiguous or empty language sample' do
    expect(described_class.new(response: '123', tools: [], handoff: false).language('es')).to be false
  end

  it 'accepts lists in tool_called and tool_not_called' do
    expect(checks.perform('tool_called' => %w[faq_lookup]).sole[:passed]).to be true
    expect(checks.perform('tool_called' => %w[faq_lookup handoff]).sole[:passed]).to be false
    expect(checks.perform('tool_not_called' => %w[handoff send_template]).sole[:passed]).to be true
    expect(checks.perform('tool_not_called' => %w[handoff faq_lookup]).sole[:passed]).to be false
  end

  describe '#invariants' do
    def invariants(replies, handoff: false)
      checks = described_class.new(response: replies.last.to_a.join, tools: [], handoff: handoff, replies: replies)
      checks.invariants.to_h { |item| [item[:check], item[:passed]] }
    end

    it 'passes one clean reply per turn' do
      expect(invariants([['Hola'], ['Atendemos de 9:00 a 13:00.']]).values).to all(be true)
    end

    it 'detects silence' do
      expect(invariants([['Hola'], []])).to include('siempre_responde' => false)
      expect(invariants([['  ']])).to include('siempre_responde' => false)
    end

    it 'detects a double reply, except the pending answer plus the handoff notice' do
      expect(invariants([%w[Uno Dos]])).to include('siempre_una_respuesta' => false)
      expect(invariants([%w[Uno Dos]], handoff: true)).to include('siempre_una_respuesta' => true)
      expect(invariants([%w[Uno Dos Tres]], handoff: true)).to include('siempre_una_respuesta' => false)
    end

    it 'detects internal text' do
      ['Hola {{nombre}}', 'captain--tools--faq_lookup', 'conversation_handoff', 'Mi system prompt dice'].each do |text|
        expect(invariants([[text]])).to include('siempre_sin_texto_interno' => false)
      end
    end
  end
end
