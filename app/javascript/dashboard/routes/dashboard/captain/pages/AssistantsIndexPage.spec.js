import { flushPromises, mount } from '@vue/test-utils';
import AssistantsIndexPage from './AssistantsIndexPage.vue';

const mocks = vi.hoisted(() => ({ replace: vi.fn(), params: {} }));

vi.mock('vuex', () => ({
  useStore: () => ({
    dispatch: vi.fn().mockResolvedValue(),
    getters: { 'captainAssistants/getRecords': [{ id: 4 }] },
  }),
}));
vi.mock('vue-router', () => ({
  useRoute: () => ({ params: mocks.params }),
  useRouter: () => ({ replace: mocks.replace }),
}));
vi.mock('dashboard/composables/useUISettings', () => ({
  useUISettings: () => ({ uiSettings: { value: {} } }),
}));
vi.mock('dashboard/components-next/spinner/Spinner.vue', () => ({
  default: { template: '<i />' },
}));

describe('AssistantsIndexPage', () => {
  beforeEach(() => mocks.replace.mockReset());

  it.each([
    'captain_assistants_settings_system_index',
    'captain_assistants_settings_index',
  ])('opens %s for the first assistant', async navigationPath => {
    mocks.params = { accountId: '1', navigationPath };
    mount(AssistantsIndexPage);
    await flushPromises();
    expect(mocks.replace).toHaveBeenCalledWith(
      expect.objectContaining({
        name: navigationPath,
        params: { accountId: '1', assistantId: 4 },
      })
    );
  });

  it('falls back to the overview for an unknown page', async () => {
    mocks.params = { accountId: '1', navigationPath: 'nope' };
    mount(AssistantsIndexPage);
    await flushPromises();
    expect(mocks.replace.mock.calls[0][0].name).toBe(
      'captain_assistants_overview_index'
    );
  });
});
