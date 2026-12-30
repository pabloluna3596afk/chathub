import { computed } from 'vue';
import { useConfig } from 'dashboard/composables/useConfig';
import { usePolicy } from 'dashboard/composables/usePolicy';
import { FEATURE_FLAGS } from 'dashboard/featureFlags';

export function useCampaignAnalytics() {
  const { isEnterprise } = useConfig();
  const { shouldShowPaywall, isFeatureFlagEnabled } = usePolicy();
  const legacyAccess = computed(() =>
    isFeatureFlagEnabled(FEATURE_FLAGS.WHATSAPP_CAMPAIGNS)
  );
  const showPaywall = computed(
    () =>
      !legacyAccess.value && shouldShowPaywall(FEATURE_FLAGS.CAMPAIGN_ANALYTICS)
  );
  const canViewAnalytics = computed(
    () =>
      isEnterprise &&
      (legacyAccess.value ||
        isFeatureFlagEnabled(FEATURE_FLAGS.CAMPAIGN_ANALYTICS)) &&
      !showPaywall.value
  );

  return { canViewAnalytics, showPaywall };
}
