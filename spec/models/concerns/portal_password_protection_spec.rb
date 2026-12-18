require 'rails_helper'

RSpec.describe PortalPasswordProtection do
  let(:portal) { create(:portal, config: { visibility: 'private_with_password' }, password: 'LocalPortal2026!') }

  it 'requires a password when a portal becomes private' do
    record = build(:portal, config: { visibility: 'private_with_password' })

    expect(record).not_to be_valid
    expect(record.errors[:password]).to include("can't be blank")
  end

  it 'authenticates the password without storing cleartext' do
    expect(portal.authenticate('LocalPortal2026!')).to eq(portal)
    expect(portal.authenticate('wrong')).to be false
    expect(portal.password_digest).not_to eq('LocalPortal2026!')
  end

  it 'expires access tokens after seven days' do
    token = portal.generate_token_for(:access)
    expect(Portal.find_by_token_for(:access, token)).to eq(portal)

    travel 7.days + 1.second do
      expect(Portal.find_by_token_for(:access, token)).to be_nil
    end
  end

  it 'revokes issued access when the password changes' do
    token = portal.generate_token_for(:access)
    portal.update!(password: 'ChangedPortal2026!')

    expect(Portal.find_by_token_for(:access, token)).to be_nil
  end

  it 'revokes issued access when protection is removed and re-enabled' do
    token = portal.generate_token_for(:access)
    portal.update!(config: portal.config.merge('visibility' => 'public'))
    expect(portal.password_digest).to be_nil
    portal.update!(config: portal.config.merge('visibility' => 'private_with_password'), password: 'NewPortal2026!')

    expect(Portal.find_by_token_for(:access, token)).to be_nil
  end

  it 'does not return protected articles in the sitemap' do
    create(:article, portal: portal, status: :published)

    expect(portal.search_indexable_articles).to be_empty
  end

  it 'rejects linking an inbox to a protected portal' do
    inbox = build(:inbox, account: portal.account, portal: portal)

    expect(inbox).not_to be_valid
    expect(inbox.errors[:portal]).to be_present
  end

  it 'rejects protecting a portal already linked to an inbox' do
    public_portal = create(:portal)
    create(:inbox, account: public_portal.account, portal: public_portal)
    public_portal.assign_attributes(config: public_portal.config.merge('visibility' => 'private_with_password'), password: 'LocalPortal2026!')

    expect(public_portal).not_to be_valid
    expect(public_portal.errors[:base]).to be_present
  end
end
