require 'rails_helper'

RSpec.describe DataExports::Conversations::Rows do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:contact) { create(:contact, account: account, name: 'Ada', email: 'ada@example.com', document_number: '001234567890123456') }
  let(:conversation) { create(:conversation, account: account, contact: contact, assignee: admin) }
  let(:builder) { described_class.new(account: account, user: admin) }

  it 'preserves contact identity, human assignment, channel and the conversation link' do
    values = builder.headers.zip(builder.for_batch([conversation]).sole).to_h
    expect(values).to include(
      'display_id' => conversation.display_id, 'assignee' => admin.name, 'contact_name' => 'Ada',
      'contact_email' => 'ada@example.com', 'contact_document_number' => '001234567890123456',
      'inbox' => conversation.inbox.name, 'channel' => conversation.inbox.channel_type.delete_prefix('Channel::'),
      'url' => "#{ENV.fetch('FRONTEND_URL')}/app/accounts/#{account.id}/conversations/#{conversation.display_id}"
    )
  end

  it 'preserves contact and conversation attributes with colliding keys under separate columns' do
    create(:custom_attribute_definition, account: account, attribute_model: 'conversation_attribute', attribute_key: 'tier',
                                         attribute_display_type: 'text')
    create(:custom_attribute_definition, account: account, attribute_model: 'contact_attribute', attribute_key: 'tier',
                                         attribute_display_type: 'multi_list', attribute_values: %w[A B])
    contact.update!(custom_attributes: { tier: %w[A B] })
    conversation.update!(custom_attributes: { tier: 'Business' })
    values = builder.headers.zip(builder.for_batch([conversation]).sole).to_h
    expect(values).to include('tier' => 'Business', 'contact_tier' => %w[A B])
  end

  it 'exports only labels approved for the account and retains requested column order' do
    create(:label, account: account, title: 'vip')
    conversation.add_labels(%w[vip old-unapproved-label])
    selected = described_class.new(account: account, user: admin, columns: %w[labels contact_document_number display_id])
    expect(selected.for_batch([conversation])).to eq([['vip', '001234567890123456', conversation.display_id]])
  end

  it 'keeps all identity columns in the legacy CSV job after the extraction' do
    conversation
    Account::ConversationsExportJob.perform_now(account.id, admin.id)
    csv = CSV.parse(account.reload.conversations_export.download.force_encoding('UTF-8').delete_prefix("\uFEFF"), headers: true)
    expect(csv.size).to eq(1)
    expect(csv.first.to_h).to include('contact_name' => 'Ada', 'contact_document_number' => "\t001234567890123456", 'assignee' => admin.name)
  end

  %w[sold closed finished].each do |legacy_label|
    context "with retired wording #{legacy_label}" do
      let(:account) { create(:account, locale: 'es', settings: { 'resolved_label_key' => legacy_label }) }
      let(:conversation) { create(:conversation, account: account, status: :resolved) }
      let(:builder) { described_class.new(account: account, columns: %w[status_label status]) }

      it 'exports the normal Spanish status without altering its internal value' do
        expect(builder.for_batch([conversation])).to eq([%w[resuelta resolved]])
        expect(conversation.reload.status).to eq('resolved')
      end

      it 'preserves the normal English status' do
        account.update!(locale: 'en')

        expect(builder.for_batch([conversation])).to eq([%w[resolved resolved]])
      end
    end
  end
end
