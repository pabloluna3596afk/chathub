import { mount } from '@vue/test-utils';
import SidebarUpgradeBadge from '../SidebarUpgradeBadge.vue';
import {
  resolveSidebarUpgradeFeature,
  SIDEBAR_UPGRADE_FEATURES,
  UPGRADE_BADGE_TEXT_MIN_WIDTH,
  shouldShowSidebarUpgradeText,
} from '../sidebarUpgradeBadge';

vi.mock('vue-i18n', () => ({
  useI18n: () => ({ t: key => (key === 'SIDEBAR.UPGRADE' ? 'Upgrade' : key) }),
}));

const mountBadge = showText =>
  mount(SidebarUpgradeBadge, {
    props: { showText },
    global: {
      stubs: { Icon: { props: ['icon'], template: '<svg :class="icon" />' } },
    },
  });

describe('sidebar upgrade badge mode', () => {
  it('maps plan features to account flags and shows upgrades only when missing', () => {
    const enabledFlags = new Set();
    const isFeatureEnabled = flag => enabledFlags.has(flag);
    const options = {
      isFeatureEnabled,
      isSupportedInstallation: true,
    };

    expect(SIDEBAR_UPGRADE_FEATURES.automation_list.flags).toEqual([
      'automations',
      'delayed_automations',
    ]);
    expect(resolveSidebarUpgradeFeature('automation_list', options)).toBe(
      'automations'
    );
    expect(resolveSidebarUpgradeFeature('macros_wrapper', options)).toBe(
      'macros'
    );

    enabledFlags.add('delayed_automations');
    expect(resolveSidebarUpgradeFeature('automation_list', options)).toBe('');
    enabledFlags.add('macros');
    expect(resolveSidebarUpgradeFeature('macros_wrapper', options)).toBe('');
  });

  it('does not show plan upgrades outside supported installations', () => {
    expect(
      resolveSidebarUpgradeFeature('macros_wrapper', {
        isFeatureEnabled: () => false,
        isSupportedInstallation: false,
      })
    ).toBe('');
  });

  it('switches every badge to crown-only below the menu width threshold', () => {
    expect(shouldShowSidebarUpgradeText(279)).toBe(false);
    expect(shouldShowSidebarUpgradeText(200)).toBe(false);
  });

  it('shows the text at the shared width threshold', () => {
    expect(shouldShowSidebarUpgradeText(UPGRADE_BADGE_TEXT_MIN_WIDTH)).toBe(
      true
    );
  });

  it('shows a crown before Upgrade with the amber label tokens', () => {
    const wrapper = mountBadge(true);

    expect(wrapper.text()).toBe('Upgrade');
    expect(wrapper.find('.i-lucide-crown').exists()).toBe(true);
    expect(wrapper.classes()).toContain('bg-n-amber-2');
    expect(wrapper.classes()).toContain('text-n-amber-11');
  });

  it('uses an accessible crown-only label when the shared menu mode is narrow', () => {
    const wrapper = mountBadge(false);
    const crown = wrapper.get('[aria-label="Upgrade"]');

    expect(wrapper.text()).toBe('');
    expect(wrapper.classes()).toContain('!w-6');
    expect(wrapper.classes()).toContain('!px-0');
    expect(wrapper.classes()).toContain('!gap-0');
    expect(wrapper.classes()).toContain('justify-center');
    expect(crown.attributes('title')).toBeUndefined();
    expect(crown.attributes('aria-label')).toBe('Upgrade');
    expect(crown.attributes('role')).toBe('img');
  });
});
