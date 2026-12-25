import { computed } from 'vue';
import { useAccount } from 'dashboard/composables/useAccount';

// Channels that need no feature flag nor installation credential.
const ALWAYS_ACTIVE = ['api', 'whatsapp', 'sms', 'telegram', 'line'];
const BETA = ['tiktok', 'voice', 'whatsapp_call'];

/**
 * Tells which channels can be added as an inbox in the current account.
 */
export function useChannelAvailability() {
  const { currentAccount, isOnChatwootCloud } = useAccount();

  const features = computed(() => currentAccount.value?.features);
  // The account arrives without features until its details are fetched.
  const isLoading = computed(() => !features.value);
  const hasFeatures = computed(
    () => Object.keys(features.value || {}).length > 0
  );

  const isActive = key => {
    if (!hasFeatures.value) return false;

    const config = window.chatwootConfig || {};
    const {
      channel_website: website,
      channel_facebook: facebook,
      channel_email: email,
      channel_instagram: instagram,
      channel_tiktok: tiktok,
      channel_voice: voice,
    } = features.value;

    const requirements = {
      website,
      email,
      facebook: facebook && config.fbAppId,
      instagram: instagram && config.instagramAppId,
      tiktok: tiktok && config.tiktokAppId,
      voice,
      whatsapp_call: voice,
    };

    return key in requirements
      ? Boolean(requirements[key])
      : ALWAYS_ACTIVE.includes(key);
  };

  // On Chatwoot Cloud, TikTok is granted by support when the account asks.
  const canRequestAccess = key =>
    key === 'tiktok' &&
    hasFeatures.value &&
    isOnChatwootCloud.value &&
    Boolean(window.chatwootConfig?.tiktokAppId) &&
    !features.value.channel_tiktok;

  const isBeta = key => BETA.includes(key);

  return { isLoading, isActive, canRequestAccess, isBeta };
}
