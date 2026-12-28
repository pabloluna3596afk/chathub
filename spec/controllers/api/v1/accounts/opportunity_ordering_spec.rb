require 'rails_helper'

RSpec.describe 'Opportunity ordering', type: :request do
  let(:account) { create(:account) }
  let(:user) { create(:user, account: account, role: :agent) }
  let(:headers) { user.create_new_auth_token }
  let(:path) { "/api/v1/accounts/#{account.id}/opportunities" }
  let(:stage) { account.pipeline_stages.find_by!(system_key: 'new') }
  let(:amounts) { [nil, 0, 100, 100] }

  before do
    account.enable_features!('sales_pipeline')
    Pipelines::ActivateService.new(account: account).perform
  end

  %w[recent_movement oldest_movement amount_desc amount_asc].each do |sort|
    it "orders board and paginated list by #{sort}, including zero, empty, ties and cross-account isolation" do
      rows = amounts.each_with_index.map do |amount, index|
        create(:opportunity, account: account, pipeline_stage: stage, amount: amount, stage_entered_at: (4 - index).days.ago)
      end
      foreign = create(:opportunity)
      expected = case sort
                 when 'recent_movement' then rows.reverse
                 when 'oldest_movement' then rows
                 when 'amount_desc' then [rows[3], rows[2], rows[1], rows[0]]
                 else [rows[1], rows[3], rows[2], rows[0]]
                 end
      get "#{path}/board", params: { sort: sort }, headers: headers
      expect(response).to have_http_status(:ok)
      ids = response.parsed_body['stages'].find { |item| item['id'] == stage.id }['opportunities'].pluck('id')
      expect(ids).to eq(expected.map(&:id))
      expect(ids).not_to include(foreign.id)
      get path, params: { sort: sort }, headers: headers
      expect(response.parsed_body['payload'].pluck('id')).to eq(ids)
      create_list(:opportunity, 26, account: account, pipeline_stage: stage, amount: 50)
      get path, params: { sort: sort, page: 1 }, headers: headers
      first = response.parsed_body['payload'].pluck('id')
      get path, params: { sort: sort, page: 2 }, headers: headers
      second = response.parsed_body['payload'].pluck('id')
      expect(first & second).to be_empty
      expect(first.size + second.size).to eq(30)
      expect(first + second).to eq(account.opportunities.ordered_for_pipeline(sort).pluck(:id))
    end
  end

  it 'paginates open sales before older closed sales in oldest movement order' do
    won = create(:opportunity, account: account, pipeline_stage: account.pipeline_stages.find_by!(system_key: 'won'),
                               stage_entered_at: 40.days.ago, closed_at: 1.day.ago)
    lost = create(:opportunity, account: account, pipeline_stage: account.pipeline_stages.find_by!(system_key: 'lost'),
                                lost_reason: account.opportunity_lost_reasons.first, stage_entered_at: 39.days.ago, closed_at: 1.day.ago)
    opened = create_list(:opportunity, 26, account: account, pipeline_stage: stage, stage_entered_at: 2.days.ago)
    get path, params: { sort: 'oldest_movement' }, headers: headers
    first = response.parsed_body['payload']
    expect(first.pluck('status')).to eq(Array.new(25, 'open'))
    get path, params: { sort: 'oldest_movement', page: 2 }, headers: headers
    expect((first + response.parsed_body['payload']).pluck('id')).to eq(opened.reverse.map(&:id) + [lost.id, won.id])
    get "#{path}/board", params: { sort: 'oldest_movement' }, headers: headers
    columns = response.parsed_body['stages']
    expect(columns.find { |item| item['id'] == stage.id }['opportunities'].pluck('id')).to eq(opened.last(25).reverse.map(&:id))
    expect(columns.index { |item| item['kind'] == 'open' }).to be < columns.index { |item| item['kind'] == 'won' }
  end

  it 'uses the newer chat activity or stage entry and a deterministic id tie' do
    inbox = create(:inbox, account: account)
    create(:inbox_member, user: user, inbox: inbox)
    chat = create(:conversation, account: account, inbox: inbox, last_activity_at: 1.hour.ago)
    old = create(:opportunity, account: account, pipeline_stage: stage, conversation: chat, contact: chat.contact, stage_entered_at: 8.days.ago)
    moved = create(:opportunity, account: account, pipeline_stage: stage, stage_entered_at: 1.minute.ago)
    tie = create(:opportunity, account: account, pipeline_stage: stage, stage_entered_at: moved.stage_entered_at)
    get path, headers: headers
    expect(response.parsed_body['payload'].pluck('id')).to eq([tie.id, moved.id, old.id])
    expect(response.parsed_body['payload'].last['movement_at']).to be_within(0.00001).of(chat.last_activity_at.to_f)
  end

  it 'rejects unknown, empty and structured sort values in both endpoints' do
    ['invalid', '', ['amount_asc'], { value: 'amount_asc' }].each do |sort|
      [path, "#{path}/board"].each do |endpoint|
        get endpoint, params: { sort: sort }, headers: headers
        expect(response).to have_http_status(:unprocessable_entity)
      end
    end
  end

  it 'sorts contacts on the server across pages with a stable tie break' do
    rows = Array.new(28) do |index|
      contact = create(:contact, account: account, name: format('Contact %02d', 27 - index))
      create(:opportunity, account: account, contact: contact, pipeline_stage: stage)
    end
    %w[asc desc].each do |direction|
      get path, params: { sort: "name_#{direction}" }, headers: headers
      expect(response).to have_http_status(:ok)
      first = response.parsed_body['payload'].pluck('id')
      get path, params: { sort: "name_#{direction}", page: 2 }, headers: headers
      expected = direction == 'asc' ? rows.reverse : rows
      expect(first + response.parsed_body['payload'].pluck('id')).to eq(expected.map(&:id))
    end
  end

  it 'sorts stages by position and owners with empty values last in both directions' do
    later = account.pipeline_stages.where(kind: 'open').where.not(id: stage.id).order(:position).last
    owner_a = create(:user, account: account, name: 'Ana')
    owner_z = create(:user, account: account, name: 'Zoe')
    unassigned = create(:opportunity, account: account, pipeline_stage: later)
    assigned_a = create(:opportunity, account: account, pipeline_stage: stage, assignee: owner_a)
    assigned_z = create(:opportunity, account: account, pipeline_stage: later, assignee: owner_z)
    {
      'stage_asc' => [assigned_a, assigned_z, unassigned],
      'stage_desc' => [assigned_z, unassigned, assigned_a],
      'owner_asc' => [assigned_a, assigned_z, unassigned],
      'owner_desc' => [assigned_z, assigned_a, unassigned]
    }.each do |sort, expected|
      get path, params: { sort: sort }, headers: headers
      expect(response).to have_http_status(:ok)
      expect(response.parsed_body['payload'].pluck('id')).to eq(expected.map(&:id))
    end
  end

  it 'sorts retained inboxes after their conversation is gone and keeps missing inboxes last' do
    inbox_a = create(:inbox, account: account, name: 'Alpha')
    inbox_z = create(:inbox, account: account, name: 'Zeta')
    create(:inbox_member, inbox: inbox_a, user: user)
    create(:inbox_member, inbox: inbox_z, user: user)
    missing = create(:opportunity, account: account, pipeline_stage: stage)
    sale_z = create(:opportunity, account: account, pipeline_stage: stage, inbox_id: inbox_z.id)
    sale_a = create(:opportunity, account: account, pipeline_stage: stage, inbox_id: inbox_a.id)
    names = { inbox_a.id => 'Alpha', inbox_z.id => 'Zeta' }
    { 'inbox_asc' => [sale_a, sale_z, missing], 'inbox_desc' => [sale_z, sale_a, missing] }.each do |sort, expected|
      get path, params: { sort: sort }, headers: headers
      expect(response).to have_http_status(:ok)
      expect(response.parsed_body['payload'].pluck('id')).to eq(expected.map(&:id))
      expect(response.parsed_body['payload'].pluck('inbox_name')).to eq(expected.map { |item| names[item.inbox_id] })
    end
  end

  it 'keeps the feature and authentication permission boundaries' do
    get "#{path}/board", params: { sort: 'amount_desc' }
    expect(response).to have_http_status(:unauthorized)
    account.disable_features!('sales_pipeline')
    get path, params: { sort: 'amount_asc' }, headers: headers
    expect(response).to have_http_status(:forbidden)
  end
end
