require 'rails_helper'

RSpec.describe Reports::PanelAccess do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:panel) { create(:saved_report_panel, account: account, created_by: admin) }
  let(:access) { described_class.new(account: account, user: agent) }

  it 'keeps existing panels private to administrators' do
    expect(access.readable?(panel)).to be(false)
    expect(described_class.new(account: account, user: admin).readable?(panel)).to be(true)
  end

  it 'requires a current account membership even for a named recipient' do
    panel.update!(sharing: { 'mode' => 'agents', 'agent_ids' => [agent.id] })
    expect(access.readable?(panel)).to be(true)
    account.account_users.find_by!(user_id: agent.id).destroy!
    expect(access.readable?(panel)).to be(false)
  end

  it 'checks team membership again after it is revoked' do
    team = create(:team, account: account)
    membership = create(:team_member, team: team, user: agent)
    panel.update!(sharing: { 'mode' => 'teams', 'team_ids' => [team.id] })
    expect(access.readable?(panel)).to be(true)
    membership.destroy!
    expect(access.readable?(panel)).to be(false)
  end

  it 'does not allow account sharing across accounts' do
    panel.update!(sharing: { 'mode' => 'account' })
    expect(access.readable?(panel)).to be(true)
    outsider = create(:user)
    expect(described_class.new(account: account, user: outsider).readable?(panel)).to be(false)
    expect(described_class.new(account: create(:account), user: agent).readable?(panel)).to be(false)
  end

  it 'lists any number of panels with a constant number of queries' do
    team = create(:team, account: account)
    create(:team_member, team: team, user: agent)
    panels = create_list(:saved_report_panel, 4, account: account, created_by: admin)
    panels.first(3).each { |item| item.update!(sharing: { 'mode' => 'teams', 'team_ids' => [team.id] }) }
    queries = 0
    readable = nil
    ActiveSupport::Notifications.subscribed(->(*) { queries += 1 }, 'sql.active_record') { readable = access.readable_panels(panels) }
    expect(readable).to eq(panels.first(3))
    expect(queries).to eq(2)
  end
end
