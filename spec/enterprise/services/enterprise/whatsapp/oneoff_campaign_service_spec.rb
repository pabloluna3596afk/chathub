require 'rails_helper'

RSpec.describe Enterprise::Whatsapp::OneoffCampaignService do
  let(:account) { create(:account) }
  let(:whatsapp_channel) do
    create(:channel_whatsapp, account: account, provider: 'whatsapp_cloud', validate_provider_config: false, sync_templates: false)
  end
  let(:whatsapp_inbox) { whatsapp_channel.inbox }
  let(:label) { create(:label, account: account) }
  let(:template_params) do
    {
      'name' => 'ticket_status_updated',
      'namespace' => '23423423_2342423_324234234_2343224',
      'category' => 'UTILITY',
      'language' => 'en',
      'processed_params' => { 'body' => { 'name' => 'John', 'ticket_id' => '2332' } }
    }
  end
  let(:campaign) do
    create(
      :campaign,
      inbox: whatsapp_inbox,
      account: account,
      audience: [{ type: 'Label', id: label.id }],
      template_params: template_params
    )
  end

  before do
    account.enable_features!(:whatsapp_campaign)
    allow_any_instance_of(Whatsapp::OneoffCampaignService).to receive(:channel).and_return(whatsapp_channel) # rubocop:disable RSpec/AnyInstance
  end

  it 'marks contacts without phone or BSUID as skipped' do
    contact = create(:contact, account: account, phone_number: nil)
    contact.update_labels([label.title])

    expect(whatsapp_channel).not_to receive(:send_template)

    Whatsapp::OneoffCampaignService.new(campaign: campaign).perform_batch(0)

    expect(CampaignRecipient.find_by!(campaign: campaign, contact: contact)).to be_skipped
  end

  it 'sends each contact their own values and skips a contact with missing data' do
    first = create(:contact, :with_phone_number, account: account, name: 'Ana Alpha', email: 'ana@example.com')
    second = create(:contact, :with_phone_number, account: account, name: 'Bea Beta', email: 'bea@example.com')
    missing = create(:contact, :with_phone_number, account: account, email: nil)
    [first, second, missing].each { |contact| contact.update_labels([label.title]) }
    campaign.update!(template_params: template_params.deep_merge(
      'processed_params' => { 'body' => { 'name' => '{{ contact.name }}', 'ticket_id' => '{{ contact.email }}' } }
    ))
    deliveries = {}
    allow(whatsapp_channel).to receive(:send_template) do |destination, payload|
      deliveries[destination] = payload.to_json
      "wamid.#{destination}"
    end

    Whatsapp::OneoffCampaignService.new(campaign: campaign).perform_batch(0)

    expect(deliveries.keys).to contain_exactly(first.phone_number, second.phone_number)
    expect(deliveries[first.phone_number]).to include('Ana Alpha', 'ana@example.com')
    expect(deliveries[first.phone_number]).not_to include('Bea Beta', 'bea@example.com')
    expect(deliveries[second.phone_number]).to include('Bea Beta', 'bea@example.com')
    expect(deliveries[second.phone_number]).not_to include('Ana Alpha', 'ana@example.com')
    expect(CampaignRecipient.find_by!(campaign: campaign, contact: missing)).to be_skipped
    expect(campaign.reload.template_params.dig('processed_params', 'body', 'name')).to eq('{{ contact.name }}')
  end

  it 'marks phone-less contacts with multiple WhatsApp identities as skipped' do
    contact = create(:contact, account: account, phone_number: nil)
    contact.update_labels([label.title])
    create(:contact_inbox, contact: contact, inbox: whatsapp_inbox, source_id: 'IN.2081978709342942')
    create(:contact_inbox, contact: contact, inbox: whatsapp_inbox, source_id: 'IN.2081978709342943')

    expect(whatsapp_channel).not_to receive(:send_template)

    Whatsapp::OneoffCampaignService.new(campaign: campaign).perform_batch(0)

    expect(CampaignRecipient.find_by!(campaign: campaign, contact: contact)).to be_skipped
  end

  it 'marks blocked BSUID-only authentication-template recipients as skipped' do
    contact = create(:contact, account: account, phone_number: nil)
    contact.update_labels([label.title])
    create(:contact_inbox, contact: contact, inbox: whatsapp_inbox, source_id: 'IN.2081978709342942')
    whatsapp_channel.update!(
      message_templates: [
        {
          'name' => 'ticket_status_updated',
          'language' => 'en',
          'category' => 'AUTHENTICATION'
        }
      ]
    )

    expect(whatsapp_channel).not_to receive(:send_template)

    Whatsapp::OneoffCampaignService.new(campaign: campaign).perform_batch(0)

    expect(CampaignRecipient.find_by!(campaign: campaign, contact: contact)).to be_skipped
  end

  it 'does not resend a recipient whose send result was lost' do
    contact = create(:contact, :with_phone_number, account: account)
    contact.update_labels([label.title])
    recipient = campaign.campaign_recipients.create!(
      account: account,
      inbox: whatsapp_inbox,
      contact: contact,
      send_attempted_at: 1.minute.ago
    )

    expect(whatsapp_channel).not_to receive(:send_template)

    Whatsapp::OneoffCampaignService.new(campaign: campaign).perform_batch(0)

    expect(recipient.reload).to have_attributes(
      status: 'queued',
      error_message: 'Send outcome unknown after interruption; review before retrying'
    )
  end

  it 'persists the send claim before calling WhatsApp' do
    contact = create(:contact, :with_phone_number, account: account)
    contact.update_labels([label.title])

    expect(whatsapp_channel).to receive(:send_template) do
      expect(CampaignRecipient.find_by!(campaign: campaign, contact: contact).send_attempted_at).to be_present
      'wamid.claimed'
    end

    Whatsapp::OneoffCampaignService.new(campaign: campaign).perform_batch(0)
  end

  it 'stops the current batch when the campaign is completed during a send' do
    contacts = create_list(:contact, 2, :with_phone_number, account: account)
    contacts.each { |contact| contact.update_labels([label.title]) }
    campaign.processing!
    allow(whatsapp_channel).to receive(:send_template) do
      Campaign.find(campaign.id).completed!
      'wamid.before-cancellation'
    end

    Whatsapp::OneoffCampaignService.new(campaign: campaign).perform_batch(0)

    expect(whatsapp_channel).to have_received(:send_template).once
    expect(campaign.campaign_recipients.pluck(:contact_id)).to eq([contacts.first.id])
  end

  it 'keeps a timed-out send unconfirmed and does not send it again' do
    contact = create(:contact, :with_phone_number, account: account)
    contact.update_labels([label.title])
    request = stub_request(:post, /graph\.facebook\.com.*messages/).to_raise(Net::ReadTimeout)

    Whatsapp::OneoffCampaignService.new(campaign: campaign).perform_batch(0)

    expect(campaign.campaign_recipients.sole).to have_attributes(status: 'queued', source_id: nil, failed_at: nil)

    Whatsapp::OneoffCampaignService.new(campaign: campaign).perform_batch(0)

    expect(request).to have_been_requested.once
  end

  it 'does not resend or open a conversation when a successful batch is replayed' do
    contact = create(:contact, :with_phone_number, account: account)
    contact.update_labels([label.title])
    allow(whatsapp_channel).to receive(:send_template).and_return('wamid.replayed-batch')

    expect do
      2.times { Whatsapp::OneoffCampaignService.new(campaign: campaign).perform_batch(0) }
    end.not_to change(Conversation, :count)

    expect(whatsapp_channel).to have_received(:send_template).once
    expect(campaign.campaign_recipients.sole).to have_attributes(status: 'sent', source_id: 'wamid.replayed-batch')
  end
end
