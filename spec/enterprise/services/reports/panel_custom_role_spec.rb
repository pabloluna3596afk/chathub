require 'rails_helper'

RSpec.describe Reports::PanelExecutionService do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:inbox) { create(:inbox, account: account) }
  let(:panel) do
    create(:saved_report_panel, account: account, created_by: admin).tap { |item| item.update!(sharing: { 'mode' => 'account' }) }
  end

  before do
    create(:inbox_member, inbox: inbox, user: agent)
    create(:inbox_member, inbox: inbox, user: admin)
    create(:conversation, account: account, inbox: inbox, assignee: agent)
    create(:conversation, account: account, inbox: inbox, assignee: nil)
    create(:conversation, account: account, inbox: inbox, assignee: admin)
    create(:conversation, account: account, inbox: create(:inbox, account: account))
  end

  { 'conversation_manage' => 3, 'conversation_unassigned_manage' => 2, 'conversation_participating_manage' => 1, 'report_manage' => 0 }
    .each do |permission, visible|
    it "limits a shared panel to the conversations of the #{permission} role" do
      role = create(:custom_role, account: account, permissions: [permission])
      account.account_users.find_by!(user_id: agent.id).update!(custom_role: role)
      result = described_class.new(definition: panel.panel_definition, panel: panel, account: account, user: agent).perform
      expect(result[:widgets].first[:value]).to eq(visible)
    end
  end
end
