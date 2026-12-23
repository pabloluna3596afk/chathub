import { mount, flushPromises } from '@vue/test-utils';
import { reactive, ref, nextTick } from 'vue';
import SidebarGroup from '../SidebarGroup.vue';
vi.mock('../SidebarCollapsedPopover.vue', () => ({
  default: { name: 'SidebarCollapsedPopover', template: '<div/>' },
}));
vi.mock('../SidebarSubGroup.vue', () => ({
  default: { name: 'SidebarSubGroup', template: '<li/>' },
}));
vi.mock('../SidebarGroupEmptyLeaf.vue', () => ({
  default: { name: 'SidebarGroupEmptyLeaf', template: '<li/>' },
}));
const route = reactive({
  path: '/all',
  fullPath: '/all',
  name: 'all',
  params: {},
});
const expandedItem = ref(null);
const isMobile = ref(false);
const push = vi.fn();
vi.mock('vue-router', () => ({
  useRoute: () => route,
  useRouter: () => ({ push }),
}));
vi.mock('../provider', () => ({
  useSidebarContext: () => ({
    expandedItem,
    setExpandedItem: name => {
      expandedItem.value = expandedItem.value === name ? null : name;
    },
    resolvePath: to => to.path,
    resolvePermissions: () => [],
    resolveFeatureFlag: () => '',
    isAllowed: () => true,
    isCollapsed: ref(false),
    isResizing: ref(false),
    isMobile,
  }),
  usePopoverState: () => ({
    activePopover: ref(null),
    setActivePopover: vi.fn(),
    closeActivePopover: vi.fn(),
    scheduleClose: vi.fn(),
    cancelClose: vi.fn(),
  }),
}));
const render = () =>
  mount(SidebarGroup, {
    props: {
      name: 'Conversation',
      label: 'Conversations',
      children: [
        { name: 'All', label: 'All', to: { path: '/all' } },
        { name: 'Mentions', label: 'Mentions', to: { path: '/mentions' } },
      ],
    },
    global: {
      stubs: {
        Policy: { template: '<li><slot/></li>' },
        SidebarGroupHeader: {
          props: ['isExpanded', 'isActive', 'hasActiveChild'],
          emits: ['toggle'],
          template: `<button :aria-expanded="isExpanded" :data-active="isActive" @click="$emit('toggle')">Conversations</button>`,
        },
        SidebarGroupLeaf: { props: ['label'], template: '<li>{{label}}</li>' },
      },
    },
  });
describe('sidebar route changes', () => {
  it('does not attach global listeners after unmounting before the next tick', async () => {
    const windowListener = vi.spyOn(window, 'addEventListener');
    const documentListener = vi.spyOn(document, 'addEventListener');
    const wrapper = render();
    windowListener.mockClear();
    documentListener.mockClear();
    wrapper.unmount();
    await flushPromises();
    expect(windowListener.mock.calls.some(([name]) => name === 'blur')).toBe(
      false
    );
    expect(
      documentListener.mock.calls.some(([name]) => name === 'mouseleave')
    ).toBe(false);
    windowListener.mockRestore();
    documentListener.mockRestore();
  });
  beforeEach(() => {
    expandedItem.value = null;
    Object.assign(route, { path: '/all', fullPath: '/all', name: 'all' });
  });
  it('reopens the active group on returning from another section', async () => {
    const wrapper = render();
    await flushPromises();
    expect(expandedItem.value).toBe('Conversation');
    Object.assign(route, {
      path: '/settings',
      fullPath: '/settings',
      name: 'settings',
    });
    expandedItem.value = 'Settings';
    await nextTick();
    Object.assign(route, {
      path: '/mentions',
      fullPath: '/mentions',
      name: 'mentions',
    });
    await nextTick();
    expect(expandedItem.value).toBe('Conversation');
    wrapper.unmount();
  });
  it('marks a deliberately folded active group and reopens on later navigation', async () => {
    const wrapper = render();
    await flushPromises();
    await wrapper.get('button').trigger('click');
    expect(wrapper.get('button').attributes('data-active')).toBe('true');
    expect(wrapper.get('button').attributes('aria-expanded')).toBe('false');
    route.fullPath = '/all?conversation=2';
    await nextTick();
    expect(wrapper.get('button').attributes('aria-expanded')).toBe('true');
    wrapper.unmount();
  });
});

describe('MENU-01 delayed active destinations', () => {
  it.each(['team', 'folder', 'inbox', 'label'])(
    'opens a hydrated %s once and preserves a manual fold',
    async kind => {
      expandedItem.value = null;
      Object.assign(route, {
        path: `/${kind}/3`,
        fullPath: `/${kind}/3`,
        name: kind,
        params: { id: '3' },
      });
      const wrapper = render();
      try {
        await flushPromises();
        expect(expandedItem.value).toBeNull();
        const children = [
          {
            name: kind,
            label: kind,
            children: [
              {
                name: `${kind}-3`,
                label: 'Active destination',
                to: { path: `/${kind}/3` },
              },
            ],
          },
        ];
        await wrapper.setProps({ children });
        await flushPromises();
        expect(wrapper.get('button').attributes('aria-expanded')).toBe('true');
        await wrapper.get('button').trigger('click');
        await wrapper.setProps({ children: [] });
        await wrapper.setProps({ children });
        await flushPromises();
        expect(wrapper.get('button').attributes('aria-expanded')).toBe('false');
      } finally {
        wrapper.unmount();
      }
    }
  );
});

describe('tapping a group', () => {
  beforeEach(() => {
    push.mockClear();
    expandedItem.value = null;
    route.path = '/elsewhere';
    route.fullPath = '/elsewhere';
    route.name = 'elsewhere';
  });
  afterEach(() => {
    isMobile.value = false;
  });

  it('only unfolds its options on mobile, so any of them can be chosen', async () => {
    isMobile.value = true;
    const wrapper = render();
    await wrapper.get('button').trigger('click');
    expect(wrapper.get('button').attributes('aria-expanded')).toBe('true');
    expect(push).not.toHaveBeenCalled();
    await wrapper.get('button').trigger('click');
    expect(wrapper.get('button').attributes('aria-expanded')).toBe('false');
    expect(push).not.toHaveBeenCalled();
    wrapper.unmount();
  });

  it('keeps opening the first option on desktop', async () => {
    const wrapper = render();
    await wrapper.get('button').trigger('click');
    expect(push).toHaveBeenCalledWith({ path: '/all' });
    wrapper.unmount();
  });
});
