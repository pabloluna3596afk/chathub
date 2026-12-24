import { h, ref } from 'vue';
import { mount, flushPromises } from '@vue/test-utils';
import SidebarCollapsedPopover from '../SidebarCollapsedPopover.vue';
import TemplatesSidebarLeaf from '../TemplatesSidebarLeaf.vue';
const resizeObservers = vi.hoisted(() => []);
vi.mock('@vueuse/core', async original => ({
  ...(await original()),
  useResizeObserver: (target, callback) => {
    resizeObservers.push({ target, callback });
    return { stop: vi.fn() };
  },
}));
const sync = vi.hoisted(() => vi.fn());
const routerPush = vi.hoisted(() => vi.fn());
const sidebarContext = vi.hoisted(() => ({
  showUpgradeText: null,
}));
vi.mock('../provider', () => ({
  useSidebarContext: () => ({
    ...sidebarContext,
    isAllowed: () => true,
    sidebarWidth: ref(64),
    resolveUpgradeFeature: () => 'automations',
  }),
}));
vi.mock('vue-router', () => ({ useRouter: () => ({ push: routerPush }) }));
vi.mock('vue-i18n', () => ({
  useI18n: () => ({ t: key => (key === 'SIDEBAR.UPGRADE' ? 'Upgrade' : key) }),
}));
vi.mock('dashboard/composables/store', () => ({
  useMapGetter: () => ref(false),
}));
vi.mock('dashboard/composables/useWhatsAppTemplateSync', () => ({
  useWhatsAppTemplateSync: () => ({
    isSyncing: ref(false),
    canSync: ref(true),
    syncTemplates: sync,
  }),
}));
sidebarContext.showUpgradeText = ref(true);
describe('template sync sidebar', () => {
  it('renders one refresh action with the leaf both collapsed and expanded', async () => {
    const child = {
      name: 'templates',
      label: 'Plantillas y Flows',
      to: '/templates',
      showTemplateSync: true,
      component: () => h(TemplatesSidebarLeaf, { label: 'Plantillas y Flows' }),
    };
    const collapsed = mount(SidebarCollapsedPopover, {
      props: { label: 'Ajustes', children: [child] },
      global: {
        stubs: { TeleportWithDirection: { template: '<div><slot /></div>' } },
      },
    });
    await flushPromises();
    expect(collapsed.findAll('.i-lucide-refresh-cw')).toHaveLength(1);
    await collapsed
      .get('[aria-label="WHATSAPP_TEMPLATE_MGMT.SYNC_TEMPLATES"]')
      .trigger('click');
    expect(sync).toHaveBeenCalledTimes(1);
    const expanded = mount(TemplatesSidebarLeaf, {
      props: { label: child.label },
    });
    expect(expanded.findAll('.i-lucide-refresh-cw')).toHaveLength(1);
    collapsed.unmount();
    expanded.unmount();
  });
});

describe('fixed sections in the collapsed popover', () => {
  it('lists the items under a heading without an extra click', async () => {
    const wrapper = mount(SidebarCollapsedPopover, {
      props: {
        label: 'Informes',
        children: [
          { name: 'overview', label: 'Resumen', to: '/overview' },
          {
            name: 'quality',
            label: 'Calidad',
            isSection: true,
            children: [{ name: 'sla', label: 'SLA', to: '/sla' }],
          },
        ],
      },
      global: {
        stubs: { TeleportWithDirection: { template: '<div><slot /></div>' } },
      },
    });
    await flushPromises();
    expect(wrapper.findAll('button').map(button => button.text())).toEqual([
      'Resumen',
      'SLA',
    ]);
    expect(wrapper.text()).toContain('Calidad');
    wrapper.unmount();
  });
});

describe('sidebar upgrade badges in the collapsed popover', () => {
  const upgradeChildren = [
    {
      name: 'automation',
      label: 'Automatización de respuestas de clientes',
      icon: 'i-lucide-repeat',
      to: { name: 'automation_list' },
      showUpgrade: true,
    },
    {
      name: 'macros',
      label: 'Macros',
      icon: 'i-lucide-toy-brick',
      to: { name: 'macros_wrapper' },
      showUpgrade: true,
    },
  ];

  it('applies the same crown-only mode to every upgrade row', async () => {
    sidebarContext.showUpgradeText.value = false;
    const wrapper = mount(SidebarCollapsedPopover, {
      props: { label: 'Ajustes', children: upgradeChildren },
      global: {
        stubs: {
          Icon: { props: ['icon'], template: '<svg :class="icon" />' },
          TeleportWithDirection: { template: '<div><slot /></div>' },
        },
      },
    });
    await flushPromises();

    const badges = wrapper.findAll('[data-testid="sidebar-upgrade-badge"]');
    expect(badges).toHaveLength(2);
    badges.forEach(badge => {
      expect(badge.text()).toBe('');
      expect(badge.find('[aria-label="Upgrade"]').exists()).toBe(true);
    });

    wrapper.unmount();
  });

  it('opens the locked section when its upgrade badge is clicked', async () => {
    routerPush.mockClear();
    const wrapper = mount(SidebarCollapsedPopover, {
      props: { label: 'Ajustes', children: upgradeChildren },
      global: {
        stubs: {
          Icon: { props: ['icon'], template: '<svg :class="icon" />' },
          TeleportWithDirection: { template: '<div><slot /></div>' },
        },
      },
    });
    await flushPromises();

    await wrapper.get('[data-testid="sidebar-upgrade-badge"]').trigger('click');

    expect(routerPush).toHaveBeenCalledWith(upgradeChildren[0].to);
  });
});

describe('collapsed list limits', () => {
  it('keeps the active item visible and expands the remaining candidates inline', async () => {
    const children = Array.from({ length: 8 }, (_, i) => ({
      name: `channel-${i}`,
      label: `Clinic channel ${i}`,
      to: `/channels/${i}`,
    }));
    const props = {
      name: 'Conversation',
      label: 'Conversations',
      children: [{ name: 'Inboxes', label: 'Channels', children }],
      activeChild: children[7],
    };
    const wrapper = mount(SidebarCollapsedPopover, {
      props,
      global: {
        stubs: { TeleportWithDirection: { template: '<div><slot/></div>' } },
      },
    });
    await flushPromises();
    expect(
      wrapper.findAll('[data-test-id="collapsed-sidebar-leaf"]')
    ).toHaveLength(5);
    expect(wrapper.text()).toContain('Clinic channel 7');
    await wrapper
      .findAll('button')
      .find(button => button.text().includes('SIDEBAR_PRESENTATION.SHOW_ALL'))
      .trigger('click');
    expect(
      wrapper.findAll('[data-test-id="collapsed-sidebar-leaf"]')
    ).toHaveLength(8);
    wrapper.unmount();
    const reopened = mount(SidebarCollapsedPopover, {
      props,
      global: {
        stubs: { TeleportWithDirection: { template: '<div><slot/></div>' } },
      },
    });
    await flushPromises();
    expect(
      reopened.findAll('[data-test-id="collapsed-sidebar-leaf"]')
    ).toHaveLength(8);
    reopened.unmount();
  });
});

it('MENU-04 recalculates the visible bounds after a section grows and the window shrinks', async () => {
  const originalHeight = window.innerHeight;
  Object.defineProperty(window, 'innerHeight', {
    configurable: true,
    writable: true,
    value: 600,
  });
  let panelHeight = 100;
  const heightSpy = vi
    .spyOn(HTMLElement.prototype, 'offsetHeight', 'get')
    .mockImplementation(function height() {
      return this.hasAttribute('data-popover-content') ? panelHeight : 0;
    });
  const wrapper = mount(SidebarCollapsedPopover, {
    props: {
      name: 'ConversationAudit',
      label: 'Conversations',
      triggerRect: { top: 220, left: 56 },
      children: [
        {
          name: 'ChannelsAudit',
          label: 'Channels audit',
          children: Array.from({ length: 16 }, (_, i) => ({
            name: `audit-${i}`,
            label: `Channel ${i}`,
            to: `/inboxes/${i}`,
          })),
        },
      ],
    },
    global: {
      stubs: { TeleportWithDirection: { template: '<div><slot/></div>' } },
    },
  });
  try {
    await flushPromises();
    const panel = wrapper.get('[data-popover-content]');
    expect(parseFloat(panel.element.style.top)).toBe(220);
    await wrapper
      .findAll('button')
      .find(b => b.text().includes('Channels audit'))
      .trigger('click');
    panelHeight = 440;
    resizeObservers
      .find(observer => observer.target.value === panel.element)
      ?.callback([]);
    await flushPromises();
    expect(
      parseFloat(panel.element.style.top) + panelHeight
    ).toBeLessThanOrEqual(580);
    window.innerHeight = 500;
    window.dispatchEvent(new Event('resize'));
    await flushPromises();
    expect(
      parseFloat(panel.element.style.top) + panelHeight
    ).toBeLessThanOrEqual(480);
  } finally {
    wrapper.unmount();
    heightSpy.mockRestore();
    window.innerHeight = originalHeight;
  }
});
