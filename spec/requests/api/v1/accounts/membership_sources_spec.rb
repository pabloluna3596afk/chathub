require 'rails_helper'

RSpec.describe 'Independent conflicting membership matrix', type: :request do
  roles = %w[administrator agent restricted]
  kinds = %w[inbox team]
  verbs = [:post, :patch]
  [0, 1].each do |direction|
    roles.each do |role_name|
      context "with account #{direction} and #{role_name}" do
        let(:accounts) { create_list(:account, 2) }
        let(:member) { create(:user, account: account) }
        let(:other_member) { create(:user, account: other_account) }
        let(:account) { accounts[direction] }
        let(:other_account) { accounts[1 - direction] }
        let(:admin) { create(:user, account: account, role: role_name == 'administrator' ? :administrator : :agent) }

        before do
          if role_name == 'restricted'
            role = create(:custom_role, account: account, permissions: ['conversation_participating_manage'])
            account.account_users.find_by!(user: admin).update!(custom_role: role)
          end
        end

        kinds.each do |kind|
          verbs.each do |verb|
            it "rejects conflicting identifiers in #{kind} #{verb} before changing membership" do
              target = create(kind.to_sym, account: account)
              create("#{kind}_member".to_sym, kind.to_sym => target, :user => member)
              query = { user_ids: [other_member.id] }.to_query
              path = if kind == 'inbox'
                       "/api/v1/accounts/#{account.id}/inbox_members"
                     else
                       "/api/v1/accounts/#{account.id}/teams/#{target.id}/team_members"
                     end
              payload = { user_ids: [member.id] }
              payload[:inbox_id] = target.id if kind == 'inbox'

              public_send(verb, "#{path}?#{query}", headers: admin.create_new_auth_token, params: payload, as: :json)

              aggregate_failures do
                expect(role_name == 'administrator' ? [422] : [401, 403]).to include(response.status)
                expect(target.members.reload.pluck(:id)).to contain_exactly(member.id)
              end
            end
          end
        end
      end
    end
  end
end
