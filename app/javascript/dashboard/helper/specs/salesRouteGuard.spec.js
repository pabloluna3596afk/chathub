import { FEATURE_FLAGS } from 'dashboard/featureFlags';
import { routes as salesRoutes } from 'dashboard/routes/dashboard/sales/routes';
import settingsRoutes from 'dashboard/routes/dashboard/settings/salesPipeline/salesPipeline.routes';
import { validateLoggedInRoutes } from '../routeHelpers';
import store from 'dashboard/store';

const state = vi.hoisted(() => ({
  flagEnabled: true,
  loaded: true,
  reject: false,
  resolveAccount: null,
}));
vi.mock('dashboard/store', () => ({
  default: {
    getters: {
      'accounts/getAccount': () =>
        state.loaded
          ? { id: 8, features: { sales_pipeline: state.flagEnabled } }
          : {},
    },
    dispatch: vi.fn(
      () =>
        new Promise((resolve, reject) => {
          state.resolveAccount = () => {
            if (state.reject) reject(new Error('offline'));
            else {
              state.loaded = true;
              resolve({ id: 8 });
            }
          };
        })
    ),
  },
}));

const userFor = account => ({
  accounts: [
    {
      id: 8,
      status: 'active',
      permissions: account.permissions || [account.role],
      ...account,
    },
  ],
});
const route = salesRoutes.find(item => item.name === 'sales_dashboard_index');
const to = { ...route, params: { accountId: '8' } };
const settingsRoute = settingsRoutes.routes[0].children[0];
const settingsTo = { ...settingsRoute, params: { accountId: '8' } };

describe('Sales route flag and access', () => {
  beforeEach(() => {
    state.loaded = true;
    state.flagEnabled = true;
    state.reject = false;
    vi.clearAllMocks();
  });

  it('registers the production account path behind the sales flag', () => {
    expect(route.path).toBe('/app/accounts/:accountId/sales');
    expect(route.meta.featureFlag).toBe(FEATURE_FLAGS.SALES_PIPELINE);
  });

  it('redirects when the loaded account has the feature disabled', async () => {
    state.flagEnabled = false;
    await expect(
      validateLoggedInRoutes(to, userFor({ role: 'administrator' }))
    ).resolves.toBe('accounts/8/dashboard');
  });

  it.each(['agent', 'administrator'])('allows %s when enabled', async role => {
    await expect(
      validateLoggedInRoutes(to, userFor({ role }))
    ).resolves.toBeNull();
  });

  it('allows custom-role agents to use E1 Sales', async () => {
    await expect(
      validateLoggedInRoutes(
        to,
        userFor({ custom_role_id: 22, permissions: [] })
      )
    ).resolves.toBeNull();
  });

  it('denies custom roles and allows administrators on E2 pipeline settings', async () => {
    await expect(
      validateLoggedInRoutes(settingsTo, userFor({ role: 'agent' }))
    ).resolves.toBe('accounts/8/dashboard');
    await expect(
      validateLoggedInRoutes(
        settingsTo,
        userFor({ custom_role_id: 22, permissions: [] })
      )
    ).resolves.toBe('accounts/8/dashboard');
    await expect(
      validateLoggedInRoutes(settingsTo, userFor({ role: 'administrator' }))
    ).resolves.toBeNull();
  });

  it('awaits loading the explicit cold account before reading the sales flag', async () => {
    state.loaded = false;
    const result = validateLoggedInRoutes(
      to,
      userFor({ role: 'administrator' })
    );
    expect(store.dispatch).toHaveBeenCalledWith('accounts/get', {
      accountId: 8,
      silent: true,
    });
    state.resolveAccount();
    await expect(result).resolves.toBeNull();
  });

  it('fails closed if a cold account fetch fails', async () => {
    state.loaded = false;
    state.reject = true;
    const result = validateLoggedInRoutes(
      to,
      userFor({ role: 'administrator' })
    );
    state.resolveAccount();
    await expect(result).resolves.toBe('accounts/8/dashboard');
  });
});
