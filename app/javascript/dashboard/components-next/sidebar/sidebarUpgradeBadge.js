import { FEATURE_FLAGS } from 'dashboard/featureFlags';

export const UPGRADE_BADGE_TEXT_MIN_WIDTH = 280;

export const SIDEBAR_UPGRADE_FEATURES = Object.freeze({
  automation_list: {
    key: 'automations',
    flags: [FEATURE_FLAGS.AUTOMATIONS, FEATURE_FLAGS.DELAYED_AUTOMATIONS],
  },
  macros_wrapper: {
    key: 'macros',
    flags: [FEATURE_FLAGS.MACROS],
  },
});

export const resolveSidebarUpgradeFeature = (
  routeName,
  { isFeatureEnabled, isSupportedInstallation } = {}
) => {
  const feature = SIDEBAR_UPGRADE_FEATURES[routeName];

  if (!feature || !isSupportedInstallation || !isFeatureEnabled) return '';

  return feature.flags.some(isFeatureEnabled) ? '' : feature.key;
};

export const shouldShowSidebarUpgradeText = sidebarWidth =>
  sidebarWidth >= UPGRADE_BADGE_TEXT_MIN_WIDTH;
