import { h, ref } from 'vue';
import { mount, flushPromises } from '@vue/test-utils';
import SidebarCollapsedPopover from '../SidebarCollapsedPopover.vue';
import TemplatesSidebarLeaf from '../TemplatesSidebarLeaf.vue';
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
