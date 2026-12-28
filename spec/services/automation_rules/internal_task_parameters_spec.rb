require 'rails_helper'

RSpec.describe AutomationRules::InternalTaskParameters do
  subject(:parameters) { described_class.new(params, account: account) }

  let(:account) { create(:account) }
  let(:params) { [{ 'title' => 'Call the customer' }] }

  before { account.enable_features!('internal_tasks') }

  it 'rejects the action when the account does not have internal tasks' do
    account.disable_features!('internal_tasks')

    expect(parameters.error).to include('internal_tasks feature is not enabled')
  end

  it 'accepts only the required title' do
    expect(parameters.error).to be_nil
  end

  it 'accepts a team and active template from the account' do
    team = create(:team, account: account)
    template = TaskTemplate.create!(account: account, key: 'callback', title: 'Call back', default_team: team)
    params.first.merge!('team_id' => team.id, 'task_template_id' => template.id)

    expect(parameters.error).to be_nil
    expect(parameters.task_params(create(:conversation, account: account))).to include(team_id: team.id, task_template_id: template.id)
  end

  it 'rejects another account team' do
    params.first['team_id'] = create(:team).id

    expect(parameters.error).to include('team_id')
  end

  it 'rejects another account template' do
    template = TaskTemplate.create!(account: create(:account), key: 'callback', title: 'Call back')
    params.first['task_template_id'] = template.id

    expect(parameters.error).to include('task_template_id')
  end

  it 'rejects inactive templates' do
    template = TaskTemplate.create!(account: account, key: 'callback', title: 'Call back', active: false)
    params.first['task_template_id'] = template.id

    expect(parameters.error).to include('task_template_id')
  end

  [nil, '1', [], {}].product(%w[team_id task_template_id]).each do |value, field|
    it "rejects #{field} with value #{value.inspect}" do
      params.first[field] = value

      expect(parameters.error).to include(field)
    end
  end

  [nil, [], {}, 'task', [{ 'title' => 'Task' }, {}], [{ 'title' => nil }], [{ 'title' => 1 }],
   [{ 'title' => ' ' }], [{ 'title' => 'Task', 'unknown' => true }]].each do |value|
    context "with malformed parameters #{value.inspect}" do
      let(:params) { value }

      it 'names the action in the error' do
        expect(parameters.error).to include('create_internal_task')
      end
    end
  end

  [nil, [], {}, { 'duration' => '2', 'unit' => 'days' }, { 'duration' => 0, 'unit' => 'days' },
   { 'duration' => -1, 'unit' => 'hours' }, { 'duration' => 1.5, 'unit' => 'hours' },
   { 'duration' => 1, 'unit' => 'weeks' }, { 'duration' => 366, 'unit' => 'days' },
   { 'duration' => 8761, 'unit' => 'hours' }, { 'duration' => 525_601, 'unit' => 'minutes' },
   { 'duration' => 1, 'unit' => 'days', 'extra' => true }].each do |due_in|
    context "with invalid due_in #{due_in.inspect}" do
      let(:params) { [{ 'title' => 'Task', 'due_in' => due_in }] }

      it 'rejects the due date with an action-specific error' do
        expect(parameters.error).to include('create_internal_task', 'due_in')
      end
    end
  end

  [{ 'duration' => 365, 'unit' => 'days' }, { 'duration' => 8760, 'unit' => 'hours' },
   { 'duration' => 525_600, 'unit' => 'minutes' }].each do |due_in|
    context "with maximum due_in #{due_in.inspect}" do
      let(:params) { [{ 'title' => 'Task', 'due_in' => due_in }] }

      it 'accepts the shared 365-day limit' do
        expect(parameters.error).to be_nil
      end
    end
  end
end
