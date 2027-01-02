require 'rails_helper'

RSpec.describe 'Captain core rules prompt' do # rubocop:disable RSpec/DescribeClass
  let(:rules) { Rails.root.join('enterprise/lib/captain/prompts/snippets/core_rules.liquid').read }

  it 'asks for short, non-repeating replies' do
    expect(rules).to include('one idea per message and at most two short sentences')
    expect(rules).to include('Never repeat yourself')
    expect(rules).to include('do not restate or paraphrase')
  end

  it 'still renders inside the assistant prompt' do
    prompt = Captain::PromptRenderer.render('assistant', { 'product_name' => 'Acme', 'description' => 'Ventas' }.with_indifferent_access)

    expect(prompt).to include('one idea per message')
  end

  it 'identifies human messages as already told to the customer in the assistant prompt' do
    prompt = Captain::PromptRenderer.render('assistant', { 'product_name' => 'Acme', 'description' => 'Sales' }.with_indifferent_access)

    expect(prompt).to include('Messages that start with `[Human agent]:` were written by a person from the team')
    expect(prompt).to include('never contradict it, never repeat it, and never claim you wrote it')
  end

  describe 'handoff offers' do
    let(:base) { { 'product_name' => 'Acme', 'description' => 'Ventas' } }

    def render(extra = {}) = Captain::PromptRenderer.render('assistant', base.merge(extra).with_indifferent_access)

    it 'always offers a person when the data is missing, and hands off only after an acceptance or when the customer already asked' do
      prompt = render

      expect(prompt).to include('in the same message, offer to pass them to a person')
      expect(prompt).to include('only after they ask for or accept it; hand off straight away when they already asked for a person, are upset')
      expect(prompt).to include('(offer first; transfer once they accept)')
    end

    it 'tells an assistant without an agenda not to promise that the team will confirm a time' do
      expect(render).to include('You cannot book or schedule appointments here')
    end

    it 'does not say it with an agenda connected' do
      appointments = { 'slot_duration_minutes' => 30, 'min_notice_minutes' => 60, 'booking_window_days' => 30, 'required_contact_fields' => [],
                       'buttons' => {} }

      expect(render('appointments' => appointments)).not_to include('You cannot book or schedule appointments here')
    end

    it 'gives the appointment data in the chat when the customer asks for the reminder' do
      appointments = { 'slot_duration_minutes' => 30, 'min_notice_minutes' => 60, 'booking_window_days' => 30, 'required_contact_fields' => [],
                       'buttons' => {} }

      expect(render('appointments' => appointments)).to include('give them the date, time and service in the chat')
    end
  end
end
