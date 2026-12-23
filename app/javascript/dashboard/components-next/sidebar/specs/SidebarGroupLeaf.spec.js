import { mount } from '@vue/test-utils';
import { h, ref } from 'vue';
import SidebarGroupLeaf from '../SidebarGroupLeaf.vue';
import SidebarUpgradeBadge from '../SidebarUpgradeBadge.vue';

vi.mock('vue-i18n', () => ({
  useI18n: () => ({ t: key => (key === 'SIDEBAR.UPGRADE' ? 'Upgrade' : key) }),
}));

const sidebarContext = vi.hoisted(() => ({
  showUpgradeText: null,
}));
vi.mock('../provider', () => ({
  useSidebarContext: () => ({
    ...sidebarContext,
    resolvePermissions: () => [],
    resolveFeatureFlag: () => '',
  }),
}));
sidebarContext.showUpgradeText = ref(true);

const PolicyStub = {
  props: ['as', 'permissions', 'featureFlag'],
  template: '<li><slot /></li>',
};

const RouterLinkStub = {
  props: ['to'],
  template: '<a><slot /></a>',
};

const mountLeaf = props =>
  mount(SidebarGroupLeaf, {
    props: {
      label: 'Support',
      to: '/support',
      ...props,
    },
    global: {
      stubs: {
        Icon: { props: ['icon'], template: '<svg :class="icon" />' },
        Policy: PolicyStub,
        RouterLink: RouterLinkStub,
      },
      mocks: {
        $t: key => (key === 'SIDEBAR.UPGRADE' ? 'Upgrade' : key),
      },
    },
  });

describe('SidebarGroupLeaf', () => {
  beforeEach(() => {
    sidebarContext.showUpgradeText.value = true;
  });

  it('renders unread badge when count is present', () => {
    const wrapper = mountLeaf({ badgeCount: 7 });
    const badge = wrapper.find('[data-test-id="sidebar-unread-badge"]');

    expect(badge.exists()).toBe(true);
    expect(badge.text()).toBe('7');
  });

  it('does not render unread badge when count is zero', () => {
    const wrapper = mountLeaf({ badgeCount: 0 });

    expect(wrapper.find('[data-test-id="sidebar-unread-badge"]').exists()).toBe(
      false
    );
  });

  it('caps large unread counts', () => {
    const wrapper = mountLeaf({ badgeCount: 120 });

    expect(wrapper.find('[data-test-id="sidebar-unread-badge"]').text()).toBe(
      '99+'
    );
  });

  it('passes unread count to custom leaf components', () => {
    const wrapper = mountLeaf({
      badgeCount: 4,
      component: leafProps =>
        h(
          'span',
          { 'data-test-id': 'custom-leaf-count' },
          leafProps.badgeCount
        ),
    });

    expect(wrapper.find('[data-test-id="custom-leaf-count"]').text()).toBe('4');
  });

  it('shows the crown before the Upgrade label in text mode', () => {
    const wrapper = mountLeaf({ showUpgrade: true });

    const badge = wrapper.getComponent(SidebarUpgradeBadge);
    expect(badge.props('showText')).toBe(true);
    expect(badge.text()).toBe('Upgrade');
    expect(badge.find('.i-lucide-crown').exists()).toBe(true);
  });

  it('shows every badge as an accessible crown in the shared narrow menu mode', () => {
    sidebarContext.showUpgradeText.value = false;
    const longLabel = mountLeaf({
      label: 'Atributos personalizados para conversaciones',
      showUpgrade: true,
    });
    const shortLabel = mountLeaf({
      label: 'Macros',
      showUpgrade: true,
    });

    [longLabel, shortLabel].forEach(wrapper => {
      const badge = wrapper.getComponent(SidebarUpgradeBadge);
      const crown = badge.get('[aria-label="Upgrade"]');

      expect(badge.props('showText')).toBe(false);
      expect(badge.text()).toBe('');
      expect(crown.attributes('title')).toBeUndefined();
      expect(crown.attributes('aria-label')).toBe('Upgrade');
      expect(crown.attributes('role')).toBe('img');
      expect(wrapper.get('a').attributes('title')).toBeUndefined();
      expect(wrapper.get('a').attributes('aria-label')).toBe(
        wrapper.props('label')
      );
    });
  });

  it('keeps upgrade entries as section links', () => {
    const wrapper = mountLeaf({ showUpgrade: true });

    expect(wrapper.getComponent(RouterLinkStub).props('to')).toBe('/support');
    expect(wrapper.find('[aria-haspopup="dialog"]').exists()).toBe(false);
  });
});
