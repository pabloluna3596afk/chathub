require 'rails_helper'

RSpec.describe Campaigns::AudiencePreviewService do
  let(:account) { create(:account) }
  let(:inbox) { create(:channel_sms, account: account).inbox }
  let(:audience_label) { create(:label, account: account, title: 'audience') }
  let(:conversation_label) { create(:label, account: account, title: 'conversation-only') }
  let(:contact) { create(:contact, account: account, phone_number: '+593989990101') }
  let(:other_contact) { create(:contact, account: account, phone_number: '+593989990102') }
  let(:conversation) { create(:conversation, account: account, inbox: inbox, contact: contact) }
  let(:other_conversation) { create(:conversation, account: account, inbox: inbox, contact: other_contact) }

  before do
    contact.update_labels([audience_label.title])
    conversation.update_labels([conversation_label.title])
    other_conversation.update_labels([audience_label.title])
  end

  it 'counts contact labels without including matching conversation labels' do
    preview = described_class.new(account: account, inbox: inbox, audience: [{ id: audience_label.id, type: 'Label' }]).perform

    expect(preview).to eq(total: 1, with_phone: 1, eligible: 1)
    expect(other_contact.reload.label_list).to be_empty
    expect(conversation.reload.label_list).to eq([conversation_label.title])
  end

  it 'returns no audience for a label assigned only to a conversation' do
    preview = described_class.new(account: account, inbox: inbox, audience: [{ id: conversation_label.id, type: 'Label' }]).perform

    expect(preview).to eq(total: 0, with_phone: 0, eligible: 0)
    expect(contact.reload.label_list).to eq([audience_label.title])
  end

  it 'previews one audience contact and counts unresolved values using the delivery processor' do
    contact.update!(name: 'Ana', email: 'ana@example.com')
    other_contact.update!(name: 'Luis', email: nil)
    other_contact.update_labels([audience_label.title])
    params = { 'processed_params' => { 'body' => { 'name' => '{{ contact.name }}', 'email' => '{{ contact.email }}' } } }

    preview = described_class.new(account: account, inbox: inbox, audience: [{ id: audience_label.id }], template_params: params).perform

    expect(preview[:template_preview]).to eq(
      skipped: 1, contact: { id: contact.id, name: 'Ana' }, processed_params: { 'body' => { 'name' => 'Ana', 'email' => 'ana@example.com' } }
    )
    expect(params.dig('processed_params', 'body', 'name')).to eq('{{ contact.name }}')
  end

  it 'checks missing values across the audience including phone-less contacts but excludes other accounts' do
    contact.update!(phone_number: nil, email: nil)
    outsider = create(:contact, email: nil)
    outsider.update_labels([audience_label.title])
    params = { 'processed_params' => { 'body' => { 'email' => '{{ contact.email }}' } } }

    preview = described_class.new(account: account, inbox: inbox, audience: [{ id: audience_label.id }], template_params: params).perform

    expect(preview[:template_preview]).to eq(skipped: 1, contact: nil, processed_params: nil)
  end

  it 'uses the saved campaign sender when previewing an existing campaign' do
    sender = create(:user, account: account, name: 'Sender Name')
    campaign = create(:campaign, account: account, inbox: inbox, sender: sender)
    params = { 'processed_params' => { 'body' => { 'sender' => '{{ agent.name }}' } } }

    preview = described_class.new(
      account: account, inbox: inbox, audience: [{ id: audience_label.id }], template_params: params, campaign: campaign
    ).perform

    expect(preview.dig(:template_preview, :processed_params, 'body', 'sender')).to eq('Sender Name')
    expect(preview.dig(:template_preview, :skipped)).to eq(0)
  end

  it 'reports final receivable contacts and the specific missing field' do
    contact.update!(email: 'ana@example.test')
    other_contact.update!(email: nil)
    other_contact.update_labels([audience_label.title])
    params = { 'processed_params' => { 'body' => { 'email' => '{{ contact.email }}' } } }

    preview = described_class.new(account: account, inbox: inbox, audience: [{ id: audience_label.id }], template_params: params).perform

    expect(preview.dig(:delivery, :receivable)).to eq(1)
    expect(preview.dig(:delivery, :omissions).first).to include(field: 'body.email', count: 1)
    expect(preview.dig(:delivery, :omissions).first[:contacts].sole[:id]).to eq(other_contact.id)
  end

  it 'provides the sample without scanning the full audience for a count' do
    service = described_class.new(account: account, inbox: inbox, audience: [{ id: audience_label.id }],
                                  template_params: { 'processed_params' => { 'body' => { 'name' => '{{ contact.name }}' } } }, mode: 'sample')
    expect(service).not_to receive(:count_delivery)

    expect(service.perform.dig(:template_preview, :contact, :id)).to eq(contact.id)
  end

  it 'counts a WhatsApp BSUID without a phone and rejects ambiguous identities like delivery does' do
    channel = create(:channel_whatsapp, account: account, provider: 'whatsapp_cloud', validate_provider_config: false, sync_templates: false)
    channel.update!(message_templates: [{ 'name' => 'hello', 'language' => 'en', 'category' => 'UTILITY' }])
    contact.update!(phone_number: nil)
    create(:contact_inbox, contact: contact, inbox: channel.inbox, source_id: 'IN.2081978709342942')
    params = { 'name' => 'hello', 'language' => 'en', 'processed_params' => { 'body' => { 'name' => '{{ contact.name }}' } } }
    service = described_class.new(account: account, inbox: channel.inbox, audience: [{ id: audience_label.id }], template_params: params)

    expect(service.perform.dig(:delivery, :receivable)).to eq(1)
    channel.update!(message_templates: [{ 'name' => 'hello', 'language' => 'en', 'category' => 'AUTHENTICATION' }])
    expect(service.perform.dig(:delivery, :receivable)).to eq(0)
    channel.update!(message_templates: [{ 'name' => 'hello', 'language' => 'en', 'category' => 'UTILITY' }])
    create(:contact_inbox, contact: contact, inbox: channel.inbox, source_id: 'IN.2081978709342943')
    expect(service.perform.dig(:delivery, :receivable)).to eq(0)
  end

  it 'reuses unchanged counts and invalidates them when contact values change' do
    original_cache = Rails.cache
    Rails.cache = ActiveSupport::Cache::MemoryStore.new
    contact.update!(email: nil)
    params = { 'processed_params' => { 'body' => { 'email' => '{{ contact.email }}', 'fixed' => 'first' } } }
    service = described_class.new(account: account, inbox: inbox, audience: [{ id: audience_label.id }], template_params: params)
    allow(service).to receive(:count_delivery).and_call_original

    expect(service.perform.dig(:delivery, :receivable)).to eq(0)
    params['processed_params']['body']['fixed'] = 'second'
    expect(service.perform.dig(:delivery, :receivable)).to eq(0)
    expect(service).to have_received(:count_delivery).once
    contact.update!(email: 'now@example.test')
    expect(service.perform.dig(:delivery, :receivable)).to eq(1)
    expect(service).to have_received(:count_delivery).twice
  ensure
    Rails.cache = original_cache
  end

  it 'finds a usable example after the initial sample once the full count is available' do
    original_cache = Rails.cache
    Rails.cache = ActiveSupport::Cache::MemoryStore.new
    contact.update!(email: nil)
    create_list(:contact, described_class::SAMPLE_LIMIT, account: account, email: nil).each do |item|
      item.update_labels([audience_label.title])
    end
    last_contact = create(:contact, account: account, email: 'last@example.test', phone_number: '+593989990103')
    last_contact.update_labels([audience_label.title])
    params = { 'processed_params' => { 'body' => { 'email' => '{{ contact.email }}' } } }
    sample = described_class.new(account: account, inbox: inbox, audience: [{ id: audience_label.id }], template_params: params, mode: 'sample')
    counter = described_class.new(account: account, inbox: inbox, audience: [{ id: audience_label.id }], template_params: params, mode: 'count')

    expect(sample.perform.dig(:template_preview, :contact)).to be_nil
    expect(counter.perform.dig(:template_preview, :contact, :id)).to eq(last_contact.id)
    expect(sample.perform.dig(:template_preview, :contact, :id)).to eq(last_contact.id)
  ensure
    Rails.cache = original_cache
  end

  it 'resumes ordered time-limited batches without gaps or duplicates across overlapping labels' do
    stub_const('Campaigns::AudiencePreviewService::COUNT_BATCH_SIZE', 1)
    stub_const('Campaigns::AudiencePreviewService::COUNT_BUDGET', 0)
    second_label = create(:label, account: account, title: 'second-audience')
    contact.update!(email: 'ana@example.test')
    contact.update_labels([audience_label.title, second_label.title])
    other_contact.update!(email: nil)
    other_contact.update_labels([second_label.title])
    params = { 'processed_params' => { 'body' => { 'email' => '{{ contact.email }}' } } }
    options = { account: account, inbox: inbox, audience: [{ id: audience_label.id }, { id: second_label.id }], template_params: params }

    first = described_class.new(**options, mode: 'count').perform
    second = described_class.new(**options, mode: 'count', cursor: first.dig(:delivery, :next_cursor)).perform
    full = described_class.new(**options).perform

    expect(first[:total]).to eq(2)
    expect(first[:delivery]).to include(processed: 1, receivable: 1, sample_contact_id: contact.id, next_cursor: contact.id)
    expect(second[:delivery]).to include(processed: 1, receivable: 0, next_cursor: nil)
    expect(second[:delivery][:omissions].sole[:contacts].sole[:id]).to eq(other_contact.id)
    expect(first[:delivery][:receivable] + second[:delivery][:receivable]).to eq(full[:delivery][:receivable])
    expect(first[:delivery][:processed] + second[:delivery][:processed]).to eq(full[:total])
  end

  it 'caches each cursor separately and invalidates batches when contact values change' do
    original_cache = Rails.cache
    Rails.cache = ActiveSupport::Cache::MemoryStore.new
    stub_const('Campaigns::AudiencePreviewService::COUNT_BATCH_SIZE', 1)
    stub_const('Campaigns::AudiencePreviewService::COUNT_BUDGET', 0)
    other_contact.update_labels([audience_label.title])
    contact.update!(email: 'first@example.test')
    other_contact.update!(email: nil)
    params = { 'processed_params' => { 'body' => { 'email' => '{{ contact.email }}' } } }
    first = described_class.new(account: account, inbox: inbox, audience: [{ id: audience_label.id }], template_params: params, mode: 'count')
    second = described_class.new(account: account, inbox: inbox, audience: [{ id: audience_label.id }], template_params: params,
                                 mode: 'count', cursor: contact.id)
    allow(first).to receive(:count_delivery).and_call_original
    allow(second).to receive(:count_delivery).and_call_original

    expect([first.perform[:delivery][:receivable], second.perform[:delivery][:receivable]]).to eq([1, 0])
    expect([first.perform[:delivery][:receivable], second.perform[:delivery][:receivable]]).to eq([1, 0])
    expect(first).to have_received(:count_delivery).once
    expect(second).to have_received(:count_delivery).once
    other_contact.update!(email: 'second@example.test')
    expect(second.perform[:delivery][:receivable]).to eq(1)
    expect(second).to have_received(:count_delivery).twice
  ensure
    Rails.cache = original_cache
  end
end
