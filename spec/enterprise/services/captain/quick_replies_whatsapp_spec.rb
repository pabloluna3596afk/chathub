require 'rails_helper'

RSpec.describe Captain::QuickReplies do
  describe '.choice through a WhatsApp webhook' do
    let!(:account) { create(:account, locale: 'es') }
    let!(:channel) do
      create(:channel_whatsapp, account: account, provider: 'whatsapp_cloud', sync_templates: false, validate_provider_config: false)
    end
    let(:inbox) { channel.inbox }
    let(:conversation) { Conversation.find_by!(inbox: inbox) }
    let(:sender) { '593991230000' }
    let(:value) { 'jue 16/01 · 10:00 · Consulta · Ana' }
    let(:confirm) { "Sí, reservar · #{value}" }

    def deliver(message)
      base = { id: "wamid.#{SecureRandom.uuid}", from: sender, timestamp: Time.current.to_i.to_s }
      contacts = [{ wa_id: sender, profile: { name: 'Camila' } }]
      params = { object: 'whatsapp_business_account',
                 entry: [{ changes: [{ value: { contacts: contacts, messages: [base.merge(message)] } }] }] }.with_indifferent_access
      Whatsapp::IncomingMessageWhatsappCloudService.new(inbox: inbox, params: params).perform
      Conversation.find_by(inbox: inbox)&.messages&.incoming&.last
    end

    before do
      deliver(type: 'text', text: { body: 'Hola' })
      start = '2030-01-16T10:00:00-05:00'
      described_class.remember(conversation, value => { 'start' => start, 'calendar_service_id' => 3 },
                                             confirm => { 'start' => start, 'contact_id' => conversation.contact_id })
    end

    it 'stores the readable value of a tapped button and resolves it to one choice' do
      message = deliver(type: 'interactive', interactive: { type: 'button_reply', button_reply: { id: confirm, title: 'Sí, reservar' } })
      expect(message.content).to eq('Sí, reservar · jue 16/01 · 10:00 · Consulta · Ana')
      expect(described_class.choice(conversation, message.content)).to include('start' => '2030-01-16T10:00:00-05:00')
    end

    it 'stores the readable value of a tapped list row and resolves it to one choice' do
      message = deliver(type: 'interactive', interactive: { type: 'list_reply', list_reply: { id: value, title: 'jue 16/01 · 10:00' } })
      expect(message.content).to eq('jue 16/01 · 10:00 · Consulta · Ana')
      expect(described_class.choice(conversation, message.content)).to include('calendar_service_id' => 3)
    end

    it 'keeps storing the other messages as before' do
      expect(deliver(type: 'text', text: { body: 'Quiero una cita' }).content).to eq('Quiero una cita')
      other = { type: 'interactive', interactive: { type: 'button_reply', button_reply: { id: 'otro', title: 'Otro' } } }
      expect(deliver(other).content).to eq('otro')
    end
  end
end
