require 'rails_helper'

RSpec.describe FlowPolicy do
  let(:account) { create(:account) }
  let(:user) { create(:user) }
  let(:membership) { create(:account_user, account: account, user: user, role: role) }
  let(:policy) { described_class.new({ user: user, account: account, account_user: membership }, Flow) }

  context 'with an agent' do
    let(:role) { :agent }

    it 'refuses every flow management action' do
      aggregate_failures do
        %i[index? show? create? update? destroy?].each do |action|
          expect(policy.public_send(action)).to be(false)
        end
      end
    end
  end

  context 'with an administrator' do
    let(:role) { :administrator }

    it 'allows every flow management action' do
      aggregate_failures do
        %i[index? show? create? update? destroy?].each do |action|
          expect(policy.public_send(action)).to be(true)
        end
      end
    end
  end
end
