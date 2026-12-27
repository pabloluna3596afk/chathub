require 'rails_helper'

RSpec.describe Labels::UpdateService do
  let(:account) { create(:account) }
  let(:old_title) { 'consulta' }
  let(:new_title) { 'consulta-general' }
  let(:action) { { 'action_name' => 'add_label', 'action_params' => [old_title, 'otra'] } }
  let(:message) { { 'action_name' => 'send_message', 'action_params' => [old_title] } }
  let(:graph) do
    {
      'entry_node_id' => 'start',
      'nodes' => [
        { 'id' => 'start', 'type' => 'actions', 'data' => { 'actions' => [action, message], 'name' => old_title } },
        { 'id' => 'end', 'type' => 'end', 'data' => {} }
      ],
      'edges' => [{ 'from' => 'start', 'to' => 'end', 'match_label' => old_title }]
    }
  end
  let(:policy) { { 'on_complete' => { 'label' => old_title, 'status' => 'resolved' } } }
  let!(:flow) { Flow.create!(account: account, name: 'Consultas', graph: graph, exit_policy: policy) }
  let(:service) { described_class.new(new_label_title: new_title, old_label_title: old_title, account_id: account.id) }

  it 'renames label actions and exit labels without rewriting messages, node names or edge matches' do
    service.perform

    node = flow.reload.graph['nodes'].first
    expect(node.dig('data', 'actions', 0, 'action_params')).to eq([new_title, 'otra'])
    expect(node.dig('data', 'actions', 1)).to eq(message)
    expect(node.dig('data', 'name')).to eq(old_title)
    expect(flow.graph['edges']).to eq(graph['edges'])
    expect(flow.exit_policy).to eq('on_complete' => { 'label' => new_title, 'status' => 'resolved' })
  end

  it 'also renames remove_label actions on inactive flows' do
    graph['nodes'].first['data']['actions'] = [{ 'action_name' => 'remove_label', 'action_params' => [old_title] }]
    flow.update!(active: false, graph: graph)

    service.perform

    expect(flow.reload.graph.dig('nodes', 0, 'data', 'actions', 0, 'action_params')).to eq([new_title])
    expect(flow.active).to be(false)
  end

  it 'keeps other accounts and unrelated flow configurations unchanged' do
    other = Flow.create!(account: create(:account), name: 'Otra cuenta', graph: graph, exit_policy: policy)
    unrelated = Flow.create!(account: account, name: 'Sin etiquetas', graph: {}, exit_policy: {})
    timestamp = unrelated.updated_at

    service.perform
    service.perform

    expect(other.reload.graph).to eq(graph)
    expect(other.exit_policy).to eq(policy)
    expect(unrelated.reload.updated_at).to eq(timestamp)
    expect(flow.reload.graph.dig('nodes', 0, 'data', 'actions', 0, 'action_params')).to eq([new_title, 'otra'])
  end
end
