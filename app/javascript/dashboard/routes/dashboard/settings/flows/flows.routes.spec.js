import flows from './flows.routes';
import { validateLoggedInRoutes } from 'dashboard/helper/routeHelpers';

vi.mock('../SettingsWrapper.vue', () => ({ default: {} }));
vi.mock('../Wrapper.vue', () => ({ default: {} }));
vi.mock('./Index.vue', () => ({ default: {} }));
vi.mock('./Edit.vue', () => ({ default: {} }));

describe('Flow route permissions', () => {
  const routes = flows.routes.flatMap(route => route.children);

  it.each(routes.map(route => [route.name, route]))(
    'redirects agents away from %s while retaining administrator access',
    (_name, route) => {
      const target = { ...route, params: { accountId: 1 } };
      const agent = {
        accounts: [{ id: 1, status: 'active', permissions: ['agent'] }],
      };
      const administrator = {
        accounts: [{ id: 1, status: 'active', permissions: ['administrator'] }],
      };
      expect(validateLoggedInRoutes(target, agent)).toBe(
        'accounts/1/dashboard'
      );
      expect(validateLoggedInRoutes(target, administrator)).toBeNull();
    }
  );
});
