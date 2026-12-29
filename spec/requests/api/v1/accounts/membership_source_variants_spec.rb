require 'rails_helper'

RSpec.describe 'Membership request sources', type: :request do
  kinds = %w[inbox team]
  verbs = [:post, :patch, :delete]
  [0, 1].each do |direction|
    kinds.each do |kind|
      verbs.each do |verb|
        context "with account #{direction}, #{kind} and #{verb}" do
          let(:accounts) { create_list(:account, 2) }
          let(:account) { accounts[direction] }
          let(:other_account) { accounts[1 - direction] }
          let(:administrator) { create(:user, account: account, role: :administrator) }
          let(:member) { create(:user, account: account) }
          let(:new_member) { create(:user, account: account) }
          let(:other_member) { create(:user, account: other_account) }
          let(:target) { create(kind.to_sym, account: account) }
          let(:path) do
            if kind == 'inbox'
              "/api/v1/accounts/#{account.id}/inbox_members"
            else
              "/api/v1/accounts/#{account.id}/teams/#{target.id}/team_members"
            end
          end
          let(:payload) { kind == 'inbox' ? { inbox_id: target.id } : {} }

          before do
            create("#{kind}_member".to_sym, kind.to_sym => target, :user => member)
          end

          it 'rejects an invalid body even when the query names a member' do
            query = { user_ids: [member.id] }.to_query

            public_send(verb, "#{path}?#{query}", headers: administrator.create_new_auth_token,
                                                  params: payload.merge(user_ids: [other_member.id]), as: :json)

            expect(response).to have_http_status(:unprocessable_entity)
            expect(target.members.reload.ids).to contain_exactly(member.id)
          end

          it 'rejects a nonempty query paired with an empty body list' do
            query = { user_ids: [member.id] }.to_query

            public_send(verb, "#{path}?#{query}", headers: administrator.create_new_auth_token,
                                                  params: payload.merge(user_ids: []), as: :json)

            expect(response).to have_http_status(:unprocessable_entity)
            expect(target.members.reload.ids).to contain_exactly(member.id)
          end

          it 'rejects conflicting members within the same account' do
            query = { user_ids: [new_member.id] }.to_query

            public_send(verb, "#{path}?#{query}", headers: administrator.create_new_auth_token,
                                                  params: payload.merge(user_ids: [member.id]), as: :json)

            expect(response).to have_http_status(:unprocessable_entity)
            expect(target.members.reload.ids).to contain_exactly(member.id)
          end

          it 'uses the authorized top-level list for membership changes' do
            requested_ids = verb == :delete ? [member.id] : [new_member.id]
            attributes = payload.merge(user_ids: requested_ids, membership: { user_ids: [other_member.id] })

            public_send(verb, path, headers: administrator.create_new_auth_token, params: attributes, as: :json)

            expected_ids = { post: [member.id, new_member.id], patch: [new_member.id], delete: [] }.fetch(verb)
            expect(response).to have_http_status(:success)
            expect(target.members.reload.ids).to match_array(expected_ids)
          end
        end
      end
    end
  end
end
