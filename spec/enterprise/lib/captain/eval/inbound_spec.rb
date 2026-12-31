require 'rails_helper'
require_relative '../../../../captain_eval/support'

RSpec.describe Captain::Eval::Inbound do
  after { CaptainEval::Simulation.active = nil }

  let(:laboratory) { Captain::Eval::Laboratory.new }
  let(:business) { laboratory.business_for(Captain::Eval::Suite.new(names: 'citas').verticals.sole) }
  let(:phone) { '593990001234' }
  let(:inbound) { described_class.new(business: business, phone: phone) }
  let(:simulation) { CaptainEval::Support.simulated_runner && CaptainEval::Simulation.active }

  def script(*texts)
    simulation.begin_attempt('turns' => texts, 'sim' => texts.map { { 'reply' => 'Atendemos de 9:00 a 13:00.' } })
  end

  def public_replies
    inbound.conversation.messages.where(message_type: :outgoing, private: false).pluck(:content)
  end

  it 'creates the contact and conversation through the WhatsApp webhook and replies once' do
    script('hola')
    inbound.deliver(['hola'])
    conversation = inbound.conversation
    expect(conversation.contact.phone_number).to eq("+#{phone}")
    expect(conversation.messages.incoming.pluck(:content)).to eq(['hola'])
    expect(public_replies).to eq(['Atendemos de 9:00 a 13:00.'])
  end

  it 'answers a burst of four messages with a single reply (the grouping wait)' do
    script('d')
    inbound.deliver(%w[a b c d])
    expect(inbound.conversation.messages.incoming.count).to eq(4)
    expect(public_replies.size).to eq(1)
  end

  it 'does not duplicate when Meta repeats the same notice' do
    script('hola')
    inbound.deliver_twice('hola')
    expect(inbound.conversation.messages.incoming.count).to eq(1)
    expect(public_replies.size).to eq(1)
  end

  it 'sends the reply through the simulated Meta endpoint and nowhere else' do
    script('hola')
    inbound.deliver(['hola'])
    expect(WebMock).to have_requested(:post, %r{graph\.facebook\.com/.+/messages}).at_least_once
  end

  it 'leaves later jobs (silence watchdogs, closings) unexecuted' do
    script('hola')
    inbound.deliver(['hola'])
    expect(ActiveJob::Base.queue_adapter.enqueued_jobs.pluck(:job).map(&:to_s)).not_to include('Captain::Conversation::ResponseBuilderJob')
  end
end
