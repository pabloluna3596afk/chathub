import {
  getLoginRedirectURL,
  getCredentialsFromEmail,
  getReturnURLOrDefault,
} from '../AuthHelper';
import {
  saveReturnPath,
  consumeReturnPath,
} from 'dashboard/helper/returnToHelper';

describe('#return to the requested page', () => {
  const user = { accounts: [{ id: 7 }] };
  beforeEach(() => window.localStorage.clear());

  it('opens the saved page after email, Google or SSO sign in, once', () => {
    saveReturnPath('/app/accounts/7/settings/macros/3?x=1#a');
    expect(getLoginRedirectURL({ user })).toBe(
      '/app/accounts/7/settings/macros/3?x=1#a'
    );
    expect(getLoginRedirectURL({ user })).toBe('/app/accounts/7/dashboard');
  });

  it('keeps the SSO account sign in working with a saved page', () => {
    saveReturnPath('/app/accounts/7/contacts');
    expect(getLoginRedirectURL({ user, ssoAccountId: '7' })).toBe(
      '/app/accounts/7/contacts'
    );
  });

  it('lets the Shopify return and SSO conversation links win', () => {
    saveReturnPath('/app/accounts/7/contacts');
    expect(
      getLoginRedirectURL({
        user,
        ssoAccountId: '7',
        redirectUrl: 'settings/integrations/shopify',
      })
    ).toBe('/app/accounts/7/settings/integrations/shopify');
    saveReturnPath('/app/accounts/7/contacts');
    expect(
      getLoginRedirectURL({ user, ssoAccountId: '7', ssoConversationId: '12' })
    ).toBe('/app/accounts/7/conversations/12');
    expect(consumeReturnPath(user)).toBe('');
  });

  it('sends another person without access to their own home', () => {
    saveReturnPath('/app/accounts/99/settings/macros/3');
    expect(getLoginRedirectURL({ user })).toBe('/app/accounts/7/dashboard');
  });

  it('does not apply when the person has no account', () => {
    saveReturnPath('/app/accounts/7/contacts');
    expect(getLoginRedirectURL({ user: {} })).toBe('/app/');
  });

  it('serves the two factor and setup paths', () => {
    saveReturnPath('/app/accounts/7/contacts');
    expect(getReturnURLOrDefault(user)).toBe('/app/accounts/7/contacts');
    expect(getReturnURLOrDefault(user)).toBe('/app');
  });
});

describe('#URL Helpers', () => {
  describe('getLoginRedirectURL', () => {
    it('keeps the Shopify return inside an account the user can access', () => {
      const user = { accounts: [{ id: 7 }] };
      expect(
        getLoginRedirectURL({
          user,
          ssoAccountId: '9',
          redirectUrl: 'settings/integrations/shopify',
        })
      ).toBe('/app/accounts/7/settings/integrations/shopify');
      expect(
        getLoginRedirectURL({ user, redirectUrl: 'https://external.test' })
      ).toBe('/app/accounts/7/dashboard');
    });
    it('should return correct Account URL if account id is present', () => {
      expect(
        getLoginRedirectURL({
          ssoAccountId: '7500',
          user: {
            accounts: [{ id: 7500, name: 'Test Account 7500' }],
          },
        })
      ).toBe('/app/accounts/7500/dashboard');
    });

    it('should return correct conversation URL if account id and conversationId is present', () => {
      expect(
        getLoginRedirectURL({
          ssoAccountId: '7500',
          ssoConversationId: '752',
          user: {
            accounts: [{ id: 7500, name: 'Test Account 7500' }],
          },
        })
      ).toBe('/app/accounts/7500/conversations/752');
    });

    it('should return default URL if account id is not present', () => {
      expect(getLoginRedirectURL({ ssoAccountId: '7500', user: {} })).toBe(
        '/app/'
      );
      expect(
        getLoginRedirectURL({
          ssoAccountId: '7500',
          user: {
            accounts: [{ id: '7501', name: 'Test Account 7501' }],
          },
        })
      ).toBe('/app/accounts/7501/dashboard');
      expect(getLoginRedirectURL('7500', null)).toBe('/app/');
    });
  });

  describe('getCredentialsFromEmail', () => {
    it('should capitalize fullName and accountName from a standard email', () => {
      expect(getCredentialsFromEmail('john@company.com')).toEqual({
        fullName: 'John',
        accountName: 'Company',
      });
    });

    it('should handle subdomains by using the first part of the domain', () => {
      expect(getCredentialsFromEmail('jane@mail.example.org')).toEqual({
        fullName: 'Jane',
        accountName: 'Mail',
      });
    });

    it('should split by dots and capitalize each word', () => {
      expect(getCredentialsFromEmail('john.doe@acme.co')).toEqual({
        fullName: 'John Doe',
        accountName: 'Acme',
      });
    });

    it('should omit everything after + in the local part', () => {
      expect(getCredentialsFromEmail('user+tag@startup.io')).toEqual({
        fullName: 'User',
        accountName: 'Startup',
      });
    });

    it('should split by underscores and hyphens', () => {
      expect(getCredentialsFromEmail('first_last@my-company.com')).toEqual({
        fullName: 'First Last',
        accountName: 'My Company',
      });
    });
  });
});
