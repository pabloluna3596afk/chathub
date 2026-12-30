import exportsRoutes from '../exports.routes';
import { validateLoggedInRoutes } from 'dashboard/helper/routeHelpers';

vi.mock('../../../SettingsWrapper.vue', () => ({ default: {} }));
vi.mock('../ExportHistory.vue', () => ({ default: {} }));

describe('Export history routes', () => {
  const routes = exportsRoutes.routes.flatMap(route => route.children);

  describe.each(routes.map(route => [route.name, route]))(
    '%s',
    (_name, route) => {
      it.each([
        'administrator',
        'agent',
        'contact_manage',
        'contact_export',
        'conversation_manage',
      ])('lets %s reach their server-authorized export history', permission => {
        const target = { ...route, params: { accountId: 1 } };
        const user = {
          accounts: [{ id: 1, status: 'active', permissions: [permission] }],
        };
        expect(validateLoggedInRoutes(target, user)).toBeNull();
      });

      it('rejects a role with no export or conversation permission', () => {
        const target = { ...route, params: { accountId: 1 } };
        const user = {
          accounts: [
            { id: 1, status: 'active', permissions: ['contact_view_all'] },
          ],
        };
        expect(validateLoggedInRoutes(target, user)).not.toBeNull();
      });
    }
  );
});
