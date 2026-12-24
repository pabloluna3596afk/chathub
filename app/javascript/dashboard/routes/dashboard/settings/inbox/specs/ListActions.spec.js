import { mount, flushPromises } from '@vue/test-utils';
import { createRouter, createMemoryHistory } from 'vue-router';
import { createStore } from 'vuex';
import { createI18n } from 'vue-i18n';
import { ref } from 'vue';
import DropdownMenu from 'dashboard/components-next/dropdown-menu/DropdownMenu.vue';
import InboxList from '../Index.vue';
import TeamList from '../../teams/Index.vue';
import inboxMessages from 'dashboard/i18n/locale/es/inboxMgmt.json';
import teamMessages from 'dashboard/i18n/locale/es/teamsSettings.json';

vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));
vi.mock('dashboard/composables/useAdmin', () => ({
  useAdmin: () => ({ isAdmin: ref(true) }),
}));

describe('contextual inbox and team actions', () => {
  it.each([
    [InboxList, 'Atención al paciente', '/inbox/1', 'inboxes/delete'],
    [TeamList, 'Laboratorio', '/team/2', 'teams/delete'],
  ])(
    'names actions, navigates and requests confirmation before deleting (%s)',
    async (component, name, target, deleteAction) => {
      const store = createStore({
        getters: {
          'inboxes/getInboxes': () => [
            {
              id: 1,
              name: 'Atención al paciente',
              channel_type: 'Channel::WebWidget',
            },
          ],
          'inboxes/getUIFlags': () => ({}),
          'teams/getTeams': () => [
            { id: 2, name: 'Laboratorio', description: '' },
          ],
          'teams/getUIFlags': () => ({}),
        },
      });
      const dispatch = vi.spyOn(store, 'dispatch').mockResolvedValue();
      const router = createRouter({
        history: createMemoryHistory(),
        routes: [
          { path: '/', component: { template: '<div />' } },
          {
            path: '/inbox/:inboxId',
            name: 'settings_inbox_show',
            component: { template: '<div />' },
          },
          {
            path: '/team/:teamId',
            name: 'settings_teams_edit',
            component: { template: '<div />' },
          },
        ],
      });
      await router.push('/');
      const i18n = createI18n({
        legacy: false,
        locale: 'es',
        messages: { es: { ...inboxMessages, ...teamMessages } },
        missingWarn: false,
        fallbackWarn: false,
      });
      const wrapper = mount(component, {
        global: {
          plugins: [store, router, i18n],
          stubs: {
            RouterLink: true,
            SettingsLayout: {
              template: '<main><slot name="body" /><slot /></main>',
            },
            BaseSettingsHeader: true,
            Avatar: true,
            ChannelIcon: true,
            ChannelName: true,
            EmojiIcon: true,
            WootConfirmDeleteModal: {
              name: 'WootConfirmDeleteModal',
              props: ['confirmValue'],
              template: '<div />',
            },
          },
        },
      });
      await flushPromises();
      await wrapper.get('tbody tr button').trigger('click');
      await flushPromises();
      expect(router.currentRoute.value.path).toBe(target);
      await router.push('/');

      const menu = () => wrapper.get('tbody tr td:last-child button');
      expect(menu().attributes('aria-label')).toContain(name);
      const choose = async index => {
        await menu().trigger('click');
        await flushPromises();
        await wrapper
          .getComponent(DropdownMenu)
          .findAll('button')
          [index].trigger('click');
        await flushPromises();
      };
      await choose(0);
      expect(router.currentRoute.value.path).toBe(target);
      await choose(1);
      expect(
        wrapper.findComponent({ name: 'WootConfirmDeleteModal' }).exists()
      ).toBe(true);
      expect(dispatch.mock.calls.map(call => call[0])).not.toContain(
        deleteAction
      );
      wrapper.unmount();
    }
  );
});
