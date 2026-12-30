<script setup>
import { computed } from 'vue';
import { useRoute, useRouter } from 'vue-router';
import { useI18n, I18nT } from 'vue-i18n';
import Twilio from './Twilio.vue';
import ThreeSixtyDialogWhatsapp from './360DialogWhatsapp.vue';
import CloudWhatsapp from './CloudWhatsapp.vue';
import WhatsappManualSetup from './WhatsappManualSetup.vue';
import WhatsappEmbeddedSignup from './WhatsappEmbeddedSignup.vue';
import ChannelSelector from 'dashboard/components/ChannelSelector.vue';
import PageHeader from '../../SettingsSubPageHeader.vue';
import Banner from 'dashboard/components-next/banner/Banner.vue';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import { useAccount } from 'dashboard/composables/useAccount';
import { INBOX_TYPES } from 'dashboard/helper/inbox';
import { FEATURE_FLAGS } from 'dashboard/featureFlags';
import { META_RESTRICTION_STATUS_URL } from 'dashboard/constants/globals';

const route = useRoute();
const router = useRouter();
const { t } = useI18n();
const {
  isCloudFeatureEnabled,
  isOnChatwootCloud,
  isMetaInboxCreationDisabled,
} = useAccount();

const PROVIDER_TYPES = {
  WHATSAPP: 'whatsapp',
  TWILIO: 'twilio',
  WHATSAPP_CLOUD: 'whatsapp_cloud',
  WHATSAPP_EMBEDDED: 'whatsapp_embedded',
  WHATSAPP_MANUAL: 'whatsapp_manual',
  THREE_SIXTY_DIALOG: '360dialog',
};

const hasWhatsappAppId = computed(() => {
  return (
    window.chatwootConfig?.whatsappAppId &&
    window.chatwootConfig.whatsappAppId !== 'none'
  );
});

const selectedProvider = computed(() => route.query.provider);

const isWhatsappEmbeddedSignupDisabled = computed(
  () => isMetaInboxCreationDisabled.value
);

const hasWhatsappEmbeddedSignup = computed(
  () =>
    hasWhatsappAppId.value &&
    (!isOnChatwootCloud.value ||
      isCloudFeatureEnabled(FEATURE_FLAGS.WHATSAPP_EMBEDDED_SIGNUP_FLOW))
);

const shouldUseManualSetup = computed(
  () =>
    isWhatsappEmbeddedSignupDisabled.value || !hasWhatsappEmbeddedSignup.value
);

// Choosing WhatsApp goes straight to Meta whenever Meta can be used; the other
// providers stay one link away.
const shouldShowWhatsappEmbeddedSignup = computed(() =>
  selectedProvider.value
    ? selectedProvider.value === PROVIDER_TYPES.WHATSAPP &&
      hasWhatsappEmbeddedSignup.value
    : !shouldUseManualSetup.value
);

const showProviderSelection = computed(
  () => !selectedProvider.value && !shouldShowWhatsappEmbeddedSignup.value
);

const availableProviders = computed(() => [
  {
    key: PROVIDER_TYPES.WHATSAPP,
    title: t('INBOX_MGMT.ADD.WHATSAPP.PROVIDERS.WHATSAPP_CLOUD'),
    description: t(
      'INBOX_MGMT.ADD.WHATSAPP.PROVIDERS.WHATSAPP_CLOUD_MANUAL_SETUP_DESC'
    ),
    icon: 'i-woot-whatsapp',
    inbox: { channel_type: INBOX_TYPES.WHATSAPP },
  },
  {
    key: PROVIDER_TYPES.TWILIO,
    title: t('INBOX_MGMT.ADD.WHATSAPP.PROVIDERS.TWILIO'),
    description: t('INBOX_MGMT.ADD.WHATSAPP.PROVIDERS.TWILIO_DESC'),
    icon: 'i-woot-twilio',
  },
]);

const providerRoute = provider => ({
  name: route.name,
  params: route.params,
  query: { provider },
});

// The choice only shows without Meta, so WhatsApp Cloud is set up by hand.
const selectProvider = provider =>
  router.push(
    providerRoute(
      provider === PROVIDER_TYPES.WHATSAPP
        ? PROVIDER_TYPES.WHATSAPP_MANUAL
        : provider
    )
  );

const shouldShowCloudWhatsapp = provider => {
  return (
    provider === PROVIDER_TYPES.WHATSAPP_MANUAL ||
    (provider === PROVIDER_TYPES.WHATSAPP &&
      !shouldShowWhatsappEmbeddedSignup.value)
  );
};

const isManualSetup = computed(() =>
  shouldShowCloudWhatsapp(selectedProvider.value)
);

const otherProviders = [
  { key: 'TWILIO', provider: PROVIDER_TYPES.TWILIO },
  { key: 'MANUAL', provider: PROVIDER_TYPES.WHATSAPP_MANUAL },
];
</script>

<template>
  <div
    v-overlay-scrollbar
    class="col-span-6 w-full h-full min-h-0 overflow-y-auto p-6"
  >
    <div v-if="isManualSetup">
      <Banner
        v-if="
          isWhatsappEmbeddedSignupDisabled &&
          selectedProvider === PROVIDER_TYPES.WHATSAPP_MANUAL
        "
        color="amber"
        class="w-full mb-6"
      >
        <div class="flex items-start gap-3 text-start">
          <Icon
            icon="i-lucide-triangle-alert"
            class="flex-shrink-0 size-4 mt-0.5"
          />
          <span>
            {{ $t('INBOX_MGMT.ADD.WHATSAPP.API.MANUAL_RESTRICTION_WARNING') }}
            <a
              :href="META_RESTRICTION_STATUS_URL"
              class="link ui-link"
              rel="noopener noreferrer nofollow"
              target="_blank"
            >
              {{ $t('INBOX_MGMT.ADD.WHATSAPP.API.STATUS_LINK') }}
            </a>
          </span>
        </div>
      </Banner>
      <WhatsappManualSetup />
    </div>

    <div v-else-if="showProviderSelection">
      <PageHeader
        :header-title="$t('INBOX_MGMT.ADD.WHATSAPP.SELECT_PROVIDER.TITLE')"
        :header-content="
          $t('INBOX_MGMT.ADD.WHATSAPP.SELECT_PROVIDER.RESTRICTION_DESCRIPTION')
        "
      />

      <div
        class="flex flex-col rounded-lg bg-ctl-raised p-1.5 shadow-ctl-raised"
      >
        <ChannelSelector
          v-for="provider in availableProviders"
          :key="provider.key"
          :title="provider.title"
          :description="provider.description"
          :icon="provider.icon"
          :inbox="provider.inbox"
          @click="selectProvider(provider.key)"
        />
      </div>
    </div>

    <WhatsappEmbeddedSignup
      v-else-if="shouldShowWhatsappEmbeddedSignup"
      :is-disabled="isWhatsappEmbeddedSignupDisabled"
      :show-restriction-alert="isWhatsappEmbeddedSignupDisabled"
    >
      <div class="mt-5 flex flex-col gap-1.5">
        <I18nT
          v-for="{ key, provider } in otherProviders"
          :key="key"
          :keypath="`INBOX_MGMT.ADD.META_CONNECT.WHATSAPP.${key}.TEXT`"
          tag="p"
          class="mb-0 text-[0.8125rem] leading-[1.125rem]"
        >
          <template #link>
            <router-link :to="providerRoute(provider)" class="ui-link">
              {{ $t(`INBOX_MGMT.ADD.META_CONNECT.WHATSAPP.${key}.LINK`) }}
            </router-link>
          </template>
        </I18nT>
      </div>
    </WhatsappEmbeddedSignup>

    <div v-else-if="selectedProvider === PROVIDER_TYPES.TWILIO">
      <PageHeader
        :header-title="$t('INBOX_MGMT.ADD.TWILIO.TITLE')"
        :header-content="$t('INBOX_MGMT.ADD.TWILIO.DESC')"
      />
      <Twilio type="whatsapp" />
    </div>
    <ThreeSixtyDialogWhatsapp
      v-else-if="selectedProvider === PROVIDER_TYPES.THREE_SIXTY_DIALOG"
    />
    <CloudWhatsapp v-else />
  </div>
</template>
