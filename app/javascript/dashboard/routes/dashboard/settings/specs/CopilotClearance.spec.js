import { shallowMount } from '@vue/test-utils';
import { nextTick, ref } from 'vue';
import SettingsWrapper from '../SettingsWrapper.vue';
import Wrapper from '../Wrapper.vue';
import ReportsWrapper from '../reports/components/ReportsWrapper.vue';
import PaginationFooter from 'dashboard/components-next/pagination/PaginationFooter.vue';

const { visible } = vi.hoisted(() => ({ visible: { current: null } }));
vi.mock('dashboard/composables/useCopilotLauncher', () => ({
  useCopilotLauncher: () => ({ isLauncherVisible: visible.current }),
}));
vi.mock('vue-router', () => ({
  useRoute: () => ({ name: 'settings', fullPath: '/', path: '/', meta: {} }),
}));

const CLEARANCE = 'calc(env(safe-area-inset-bottom)+5rem)';

it.each([
  [
    'pagination controls',
    PaginationFooter,
    { currentPage: 1, totalItems: 32 },
    '!pe-24',
  ],
  ['settings pages', SettingsWrapper, {}, `pb-[${CLEARANCE}]`],
  [
    'framed settings pages',
    Wrapper,
    {},
    'pb-[calc(env(safe-area-inset-bottom)+4rem)]',
  ],
  [
    'full width settings pages',
    Wrapper,
    { fullWidth: true },
    '[--copilot-clearance:calc(env(safe-area-inset-bottom)_+_5rem)]',
  ],
  ['reports', ReportsWrapper, {}, `pb-[${CLEARANCE}]`],
])(
  'leaves room under %s only while the Copilot button shows',
  async (_, component, props, clearance) => {
    visible.current = ref(true);
    const wrapper = shallowMount(component, {
      props,
      global: { stubs: { RouterView: true }, mocks: { $route: {} } },
    });
    const cleared = () =>
      [wrapper.element, ...wrapper.element.querySelectorAll('*')].some(el =>
        el.classList.contains(clearance)
      );
    expect(cleared()).toBe(true);
    visible.current.value = false;
    await nextTick();
    expect(cleared()).toBe(false);
    wrapper.unmount();
  }
);
