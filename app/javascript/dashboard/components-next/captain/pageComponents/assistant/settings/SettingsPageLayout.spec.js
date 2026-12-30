import { mount } from '@vue/test-utils';
import { computed, nextTick, reactive } from 'vue';
import SettingsPageLayout from './SettingsPageLayout.vue';

const route = reactive({
  name: 'captain_assistants_settings_index',
  params: { accountId: '1', assistantId: '2' },
});
const push = vi.fn();
const uiFlags = reactive({ fetchingItem: false });
vi.mock('vue-router', () => ({
  useRoute: () => route,
  useRouter: () => ({ push }),
}));
vi.mock('vue-i18n', () => ({ useI18n: () => ({ t: key => key }) }));
vi.mock('dashboard/composables/useAccount', () => ({
  useAccount: () => ({ isCloudFeatureEnabled: () => false }),
}));
vi.mock('dashboard/composables/useAdmin', () => ({
  useAdmin: () => ({ isAdmin: computed(() => true) }),
}));
vi.mock('dashboard/composables/store', () => ({
  useMapGetter: () => computed(() => uiFlags),
}));
vi.mock(
  'dashboard/routes/dashboard/captain/assistants/settings/useAssistantSettings',
  () => ({
    useAssistantSettings: () => ({
      assistant: computed(() => ({ id: 2, config: {} })),
    }),
  })
);
vi.mock('dashboard/components-next/captain/PageLayout.vue', () => ({
  default: {
    props: ['isFetching'],
    template: '<main><slot v-if="!isFetching" name="body" /></main>',
  },
}));
vi.mock(
  'dashboard/components-next/captain/pageComponents/settings/SettingsHeader.vue',
  () => ({
    default: { template: '<div />' },
  })
);
vi.mock('./VariableDeliveryWarning.vue', () => ({
  default: { template: '<div />' },
}));

it('preserves the cached page slot while the shared route changes to another tab', async () => {
  route.name = 'captain_assistants_settings_index';
  const wrapper = mount(SettingsPageLayout, {
    props: { heading: 'Settings' },
    slots: { default: '<input aria-label="Draft" />' },
  });
  const input = wrapper.get('input');
  await input.setValue('Pending draft');
  route.name = 'captain_assistants_settings_schedule_index';
  await nextTick();
  expect(wrapper.get('input').element).toBe(input.element);
  expect(wrapper.get('input').element.value).toBe('Pending draft');
  route.name = 'captain_assistants_settings_index';
  await nextTick();
  expect(wrapper.get('input').element).toBe(input.element);
  wrapper.unmount();
});

it('keeps a loaded draft mounted while another section refreshes the assistant', async () => {
  route.name = 'captain_assistants_settings_index';
  uiFlags.fetchingItem = false;
  const wrapper = mount(SettingsPageLayout, {
    props: { heading: 'Settings' },
    slots: { default: '<input aria-label="Draft" />' },
  });
  const input = wrapper.get('input');
  await input.setValue('Pending draft');
  uiFlags.fetchingItem = true;
  await nextTick();
  expect(wrapper.get('input').element).toBe(input.element);
  uiFlags.fetchingItem = false;
  await nextTick();
  expect(wrapper.get('input').element.value).toBe('Pending draft');
  wrapper.unmount();
});
