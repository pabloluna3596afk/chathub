require 'rails_helper'

RSpec.describe Whatsapp::WebhookBatch do
  it 'preserves singleton payloads' do
    params = { phone_number: '593999999999', messages: [{ id: 'one', from: '123' }] }

    expect(described_class.new(params).split).to eq([params])
  end

  it 'splits legacy provider values without losing routing or metadata' do
    params = { phone_number: '593999999999', metadata: { provider: 'legacy' }, statuses: [{ id: 'one' }, { id: 'two' }] }

    parts = described_class.new(params).split

    expect(parts.pluck(:phone_number)).to eq(%w[593999999999 593999999999])
    expect(parts.pluck(:metadata)).to eq([params[:metadata], params[:metadata]])
    expect(parts.map { |part| part[:statuses].sole[:id] }).to eq(%w[one two])
  end

  it 'preserves call fields and emits one item for every Enterprise call or status' do
    params = { object: 'whatsapp_business_account', entry: [{ id: 'business', changes: [{ field: 'calls', value: {
      metadata: { phone_number_id: 'number' }, calls: [{ id: 'one' }, { id: 'two' }], statuses: [{ id: 'three', type: 'call' }]
    } }] }] }

    parts = described_class.new(params).split

    expect(parts.size).to eq(3)
    expect(parts.map { |part| part.dig(:entry, 0, :changes, 0, :field) }).to eq(%w[calls calls calls])
    expect(parts.map { |part| part.dig(:entry, 0, :id) }).to eq(%w[business business business])
    expect(parts.sum { |part| part.dig(:entry, 0, :changes, 0, :value).values_at(:calls, :statuses).compact.sum(&:size) }).to eq(3)
  end

  it 'retains non-message changes alongside a message change' do
    changes = [{ field: 'message_template_status_update', value: { message_template_id: 'template' } },
               { field: 'messages', value: { messages: [{ id: 'one' }] } }]
    params = { object: 'whatsapp_business_account', entry: [{ id: 'business', changes: changes }] }

    parts = described_class.new(params).split

    expect(parts.map { |part| part.dig(:entry, 0, :changes, 0, :field) }).to eq(%w[message_template_status_update messages])
  end

  it 'matches coexistence contacts by business-scoped identity' do
    params = {
      contacts: [{ user_id: 'BR.one' }, { parent_user_id: 'BR.two' }],
      message_echoes: [{ to_user_id: 'BR.one' }, { to_parent_user_id: 'BR.two' }]
    }

    expect(described_class.new(params).split.pluck(:contacts)).to eq([[params[:contacts][0]], [params[:contacts][1]]])
  end

  it 'keeps identity changes with each normal message so rotation precedes contact lookup' do
    system = { id: 'rotation', type: 'system', system: { type: 'user_changed_user_id' } }
    params = { messages: [{ id: 'one', type: 'text' }, system, { id: 'two', type: 'text' }] }

    parts = described_class.new(params).split

    expect(parts.pluck(:messages)).to eq([[params[:messages][0], system], [params[:messages][2], system]])
    expect(described_class.new(parts.first).split).to eq([parts.first])
  end

  it 'preserves the existing atomic handling of a normal message with identity changes' do
    params = { messages: [{ id: 'one', type: 'text' }, { id: 'rotation', type: 'system' }] }

    expect(described_class.new(params).split).to eq([params])
  end

  it 'does not discard system-only messages when statuses accompany them' do
    params = { messages: [{ id: 'rotation', type: 'system' }], statuses: [{ id: 'one' }, { id: 'two' }] }

    parts = described_class.new(params).split

    expect(parts.pluck(:messages).compact).to eq([params[:messages]])
    expect(parts.pluck(:statuses).compact.flatten.pluck(:id)).to eq(%w[one two])
  end
end
