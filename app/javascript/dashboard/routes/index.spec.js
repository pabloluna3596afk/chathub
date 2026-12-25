import { validateAuthenticateRoutePermission } from './index';
import store from '../store'; // This import will be mocked
import { vi } from 'vitest';
import { SESSION_STORAGE_KEYS } from 'dashboard/constants/sessionStorage';
import SessionStorage from 'shared/helpers/sessionStorage';
import { consumeReturnPath } from 'dashboard/helper/returnToHelper';
import {
  captureShopifyInstallation,
  clearShopifyInstallation,
} from 'dashboard/composables/useShopifyInstallation';

vi.mock('./dashboard/dashboard.routes', () => ({ default: { routes: [] } }));

// Mock the store module
vi.mock('../store', () => ({
  default: {
    getters: {
      isLoggedIn: false,
      getCurrentUser: {
        account_id: null,
        id: null,
        accounts: [],
      },
      'accounts/getAccount': () => ({}),
    },
    dispatch: vi.fn(() => Promise.resolve()),
  },
}));

describe('#validateAuthenticateRoutePermission', () => {
  let next;

  beforeEach(() => {
    next = vi.fn(); // Mock the next function
  });

  describe('Shopify installation authorization', () => {
    afterEach(() => {
      clearShopifyInstallation();
      vi.unstubAllGlobals();
      vi.restoreAllMocks();
    });

    it('takes an unauthenticated Shopify attempt to login in the same tab', async () => {
      store.getters.isLoggedIn = false;
      const replace = vi.fn();
      vi.stubGlobal('location', {
        hash: `#shopify_link=${'a'.repeat(64)}`,
        pathname: '/app',
        search: '',
        replace,
      });
      vi.spyOn(window.history, 'replaceState').mockImplementation(() => {});
      captureShopifyInstallation();
      await validateAuthenticateRoutePermission(
        { name: 'shopify_installation_link' },
        next
      );
      expect(replace).toHaveBeenCalledWith('/app/login');
      expect(next).not.toHaveBeenCalled();
      expect(consumeReturnPath({ accounts: [{ id: 1 }] })).toBe('');
    });

    it('takes a Shopify authorization to confirmation before choosing an account', async () => {
      store.getters.isLoggedIn = true;
      vi.stubGlobal('location', {
        hash: `#shopify_link=${'a'.repeat(64)}`,
        pathname: '/app',
        search: '',
      });
      vi.spyOn(window.history, 'replaceState').mockImplementation(() => {});
      captureShopifyInstallation();
      await validateAuthenticateRoutePermission({ name: undefined }, next);
      expect(next).toHaveBeenCalledWith('/app/shopify-link');
    });
  });

  describe('[filas 2, 3 y 4] después de entrar, cae en conectar', () => {
    afterEach(() => {
      clearShopifyInstallation();
      vi.unstubAllGlobals();
      vi.restoreAllMocks();
    });

    // Correo, Google, SSO/SAML, doble factor y cuenta nueva terminan en una
    // página del panel (cuenta, conversación o inicio) con el intento guardado.
    it.each([
      ['correo → panel de la cuenta', '/app/accounts/7/dashboard'],
      ['Google/SSO → conversación', '/app/accounts/7/conversations/12'],
      ['doble factor → /app', '/app'],
      [
        'cuenta nueva confirmada en otra pestaña → onboarding',
        '/app/accounts/7/onboarding',
      ],
    ])('%s', async (_name, pathname) => {
      store.getters.isLoggedIn = true;
      vi.stubGlobal('location', { hash: '', pathname, search: '' });
      SessionStorage.set(SESSION_STORAGE_KEYS.SHOPIFY_INSTALLATION, {
        nonce: 'a'.repeat(64),
        expiresAt: Date.now() + 60000,
      });
      captureShopifyInstallation();
      await validateAuthenticateRoutePermission({ name: 'home' }, next);
      expect(next).toHaveBeenCalledWith('/app/shopify-link');
    });
  });

  describe('when user is not logged in', () => {
    it('should redirect to login', () => {
      const to = { name: 'some-protected-route', params: { accountId: 1 } };

      // Mock the store to simulate user not logged in
      store.getters.isLoggedIn = false;

      // Mock window.location.assign
      const mockAssign = vi.fn();
      delete window.location;
      window.location = { assign: mockAssign };

      validateAuthenticateRoutePermission(to, next);

      expect(mockAssign).toHaveBeenCalledWith('/app/login');
    });

    it('remembers the requested page, with query and hash', () => {
      store.getters.isLoggedIn = false;
      window.localStorage.clear();
      delete window.location;
      window.location = { assign: vi.fn() };
      validateAuthenticateRoutePermission(
        { name: 'macros', fullPath: '/app/accounts/1/settings/macros/3?a=1#b' },
        next
      );
      expect(consumeReturnPath({ accounts: [{ id: 1 }] })).toBe(
        '/app/accounts/1/settings/macros/3?a=1#b'
      );
    });
  });

  describe('when user is logged in', () => {
    beforeEach(() => {
      // Mock the store's getter for a logged-in user
      store.getters.isLoggedIn = true;
      store.getters.getCurrentUser = {
        account_id: 1,
        id: 1,
        accounts: [
          {
            id: 1,
            role: 'agent',
            permissions: ['agent'],
            status: 'active',
          },
        ],
      };
    });

    describe('when route is not accessible to current user', () => {
      it('should redirect to dashboard', async () => {
        const to = {
          name: 'general_settings_index',
          params: { accountId: 1 },
          meta: { permissions: ['administrator'] },
        };

        await validateAuthenticateRoutePermission(to, next);

        expect(next).toHaveBeenCalledWith('/app/accounts/1/dashboard');
      });
    });

    describe('when route is accessible to current user', () => {
      beforeEach(() => {
        // Adjust store getters to reflect the user has admin permissions
        store.getters.getCurrentUser = {
          account_id: 1,
          id: 1,
          accounts: [
            {
              id: 1,
              role: 'administrator',
              permissions: ['administrator'],
              status: 'active',
            },
          ],
        };
      });

      it('should go to the intended route', async () => {
        const to = {
          name: 'general_settings_index',
          params: { accountId: 1 },
          meta: { permissions: ['administrator'] },
        };

        await validateAuthenticateRoutePermission(to, next);

        expect(next).toHaveBeenCalledWith();
      });

      it('allows viewing plans during the assistant step without completing onboarding', async () => {
        Object.assign(store.getters.getCurrentUser.accounts[0], {
          onboarding_version: 2,
          onboarding_step: 'assistant',
        });
        await validateAuthenticateRoutePermission(
          {
            name: 'billing_settings_index',
            params: { accountId: 1 },
            meta: { permissions: ['administrator'] },
          },
          next
        );
        expect(next).toHaveBeenCalledWith();
        expect(store.getters.getCurrentUser.accounts[0].onboarding_step).toBe(
          'assistant'
        );
      });
    });
  });
});
