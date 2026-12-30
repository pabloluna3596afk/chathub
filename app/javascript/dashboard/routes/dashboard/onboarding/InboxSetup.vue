<script setup>
import {
  computed,
  defineAsyncComponent,
  onMounted,
  onUnmounted,
  ref,
  watch,
} from 'vue';
import { useI18n, Translation as I18nT } from 'vue-i18n';
import { useRouter } from 'vue-router';
import { useStore, useMapGetter } from 'dashboard/composables/store';
import { useAccount } from 'dashboard/composables/useAccount';
import { useTrack } from 'dashboard/composables';
import { useWhatsappEmbeddedSignup } from 'dashboard/composables/useWhatsappEmbeddedSignup';
import { ONBOARDING_EVENTS } from 'dashboard/helper/AnalyticsHelper/events';
import { INBOX_CODE_QUERY, INBOX_TYPES } from 'dashboard/helper/inbox';
import OnboardingAPI from 'dashboard/api/onboarding';
import CaptainInboxes from 'dashboard/api/captain/inboxes';
import ChannelIcon from 'dashboard/components-next/icon/ChannelIcon.vue';
import ChannelSelector from 'dashboard/components/ChannelSelector.vue';
import OnboardingShell from './shared/OnboardingShell.vue';
import AssistantPreview from './shared/AssistantPreview.vue';
import Spinner from 'dashboard/components-next/spinner/Spinner.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import AuthFeedback from 'v3/components/Auth/AuthFeedback.vue';
import { AUTH_COMPACT_LINK_CLASS } from 'v3/components/Auth/authStyles';
import { useChannelConfig } from './inbox-setup/useChannelConfig';
import InboxChannelsDialog from './inbox-setup/InboxChannelsDialog.vue';
import LegacyInboxSetup from './LegacyInboxSetup.vue';

const WhatsappGuideDialog = defineAsyncComponent(
  () => import('./inbox-setup/WhatsappGuideDialog.vue')
);
const MOBILE_BREAKPOINT = 768;
const MOBILE_USER_AGENT = /Android|iPhone|iPad|iPod|Mobile/i;
const CURRENT_STEP = 3;
const { t } = useI18n();
const connectionSteps = computed(() => [
  {
    icon: 'i-lucide-log-in',
    label: t('ONBOARDING_WHATSAPP.STEPS.META'),
  },
  {
    icon: 'i-lucide-smartphone',
    label: t('ONBOARDING_WHATSAPP.STEPS.NUMBER'),
  },
  {
    icon: 'i-lucide-messages-square',
    label: t('ONBOARDING_WHATSAPP.STEPS.READY'),
  },
]);
const router = useRouter();
const store = useStore();
const { accountId, currentAccount, finishOnboarding, isCloudFeatureEnabled } =
  useAccount();
const { isConfigured } = useChannelConfig();
const { runEmbeddedSignup } = useWhatsappEmbeddedSignup();
const inboxes = useMapGetter('inboxes/getInboxes');
const isNewOnboarding = computed(
  () => currentAccount.value?.custom_attributes?.onboarding_version === 2
);
const isAvailable = computed(() => isConfigured('whatsapp'));
const state = ref('idle');
const createdInbox = ref(null);
const isSubmitting = ref(false);
const isFetchingInboxes = ref(false);
const completionFailed = ref(false);
const channelsDialogRef = ref(null);
const whatsappInbox = computed(
  () =>
    createdInbox.value ||
    inboxes.value.find(inbox => inbox.channel_type === INBOX_TYPES.WHATSAPP)
);
const connectedInbox = computed(() => whatsappInbox.value || inboxes.value[0]);
const isWebsiteInbox = computed(
  () => connectedInbox.value?.channel_type === INBOX_TYPES.WEB
);
const connectedInboxStatus = computed(() => {
  if (whatsappInbox.value) return t('ONBOARDING_WHATSAPP.CONNECTED');
  if (isWebsiteInbox.value) return t('ONBOARDING_WHATSAPP.WEBSITE_CREATED');
  return t('ONBOARDING_WHATSAPP.OTHER_CONNECTED');
});
const isInitial = computed(
  () => state.value === 'idle' && !connectedInbox.value && isAvailable.value
);
const windowWidth = ref(window.innerWidth);
const updateWindowWidth = () => {
  windowWidth.value = window.innerWidth;
};
onMounted(() => window.addEventListener('resize', updateWindowWidth));
onUnmounted(() => window.removeEventListener('resize', updateWindowWidth));
const isMobile = computed(
  () =>
    windowWidth.value < MOBILE_BREAKPOINT ||
    MOBILE_USER_AGENT.test(navigator.userAgent)
);
const metaTechProviderLive =
  window.chatwootConfig?.metaTechProviderLive === true;
const metaTechProviderBlack = new URL(
  '../../../assets/images/meta/meta_tech_provider_black.svg',
  import.meta.url
).href;
const metaTechProviderWhite = new URL(
  '../../../assets/images/meta/meta_tech_provider_white.svg',
  import.meta.url
).href;
const guideOpen = ref(false);
const copyStatus = ref('');
const copyFailed = ref(false);
const isCopying = ref(false);
const copyLink = async () => {
  isCopying.value = true;
  try {
    await navigator.clipboard.writeText(window.location.href);
    copyFailed.value = false;
    copyStatus.value = t('ONBOARDING_WHATSAPP.MOBILE.COPIED');
  } catch {
    copyFailed.value = true;
    copyStatus.value = t('ONBOARDING_WHATSAPP.MOBILE.COPY_ERROR');
  } finally {
    isCopying.value = false;
  }
};
const isConnecting = computed(() => state.value === 'loading');
const buttonLabel = computed(() => {
  if (isConnecting.value) return t('ONBOARDING_WHATSAPP.CONNECTING');
  return t('ONBOARDING_WHATSAPP.CONNECT');
});

const refetchInboxes = async () => {
  isFetchingInboxes.value = true;
  try {
    await store.dispatch('inboxes/get');
  } catch {
    state.value = 'error';
  } finally {
    isFetchingInboxes.value = false;
  }
};
watch(
  isNewOnboarding,
  enabled => {
    if (!enabled) return;
    useTrack(ONBOARDING_EVENTS.INBOX_SETUP_VISITED);
    refetchInboxes();
  },
  { immediate: true }
);

const connectWhatsapp = async () => {
  if (!isAvailable.value || isConnecting.value || isSubmitting.value) return;
  state.value = 'loading';
  try {
    const credentials = await runEmbeddedSignup();
    if (!credentials) {
      state.value = 'cancelled';
      return;
    }
    createdInbox.value = await store.dispatch(
      'inboxes/createWhatsAppEmbeddedSignup',
      credentials
    );
    state.value = 'success';
  } catch {
    state.value = 'error';
  }
};

const completeOnboarding = async skipped => {
  if (isSubmitting.value) return;
  isSubmitting.value = true;
  completionFailed.value = false;
  try {
    if (
      !skipped &&
      whatsappInbox.value &&
      isCloudFeatureEnabled('captain_integration') &&
      isCloudFeatureEnabled('captain_integration_v2')
    ) {
      const { data } = await OnboardingAPI.getAssistant();
      if (
        data.assistant &&
        !data.assistant.inbox_ids.includes(whatsappInbox.value.id)
      ) {
        await CaptainInboxes.create({
          assistantId: data.assistant.id,
          inboxId: whatsappInbox.value.id,
        });
      }
    }
    await finishOnboarding({
      onboarding_step: 'inbox_setup',
      inbox_setup_result:
        !skipped && whatsappInbox.value ? 'whatsapp_connected' : 'skipped',
    });
    useTrack(
      skipped
        ? ONBOARDING_EVENTS.INBOX_SETUP_SKIPPED
        : ONBOARDING_EVENTS.INBOX_SETUP_COMPLETED
    );
    await store.dispatch('setUser');
    await router.push(
      !skipped && isWebsiteInbox.value
        ? {
            name: 'settings_inbox_show',
            params: {
              accountId: accountId.value,
              inboxId: connectedInbox.value.id,
              tab: 'inbox-settings',
            },
            query: INBOX_CODE_QUERY,
          }
        : { name: 'home', params: { accountId: accountId.value } }
    );
  } catch {
    completionFailed.value = true;
  } finally {
    isSubmitting.value = false;
  }
};
</script>

<template>
  <LegacyInboxSetup v-if="currentAccount.id && !isNewOnboarding" />
  <OnboardingShell
    v-else-if="isNewOnboarding"
    :current="CURRENT_STEP"
    :title="
      isAvailable || whatsappInbox
        ? t('ONBOARDING_WHATSAPP.TITLE')
        : t('ONBOARDING_WHATSAPP.TITLE_UNAVAILABLE')
    "
    :subtitle="t('ONBOARDING_WHATSAPP.SUBTITLE')"
    :back-to="{
      name:
        isCloudFeatureEnabled('captain_integration') &&
        isCloudFeatureEnabled('captain_integration_v2')
          ? 'onboarding_assistant'
          : 'onboarding_account_details',
      params: { accountId },
    }"
    :back-disabled="isConnecting || isSubmitting"
  >
    <p
      v-if="isFetchingInboxes"
      role="status"
      class="text-[0.8125rem] text-crm-menu-text dark:text-crm-menu-text-dark"
    >
      {{ t('ONBOARDING_AUTH.LOADING') }}
    </p>
    <div
      v-if="connectedInbox"
      role="status"
      class="space-y-2 rounded-lg bg-ctl-raised p-3.5 shadow-ctl-raised"
    >
      <p class="m-0 flex items-center gap-2 font-medium">
        <span
          class="i-lucide-circle-check size-4 text-n-teal-11"
          aria-hidden="true"
        />{{ connectedInboxStatus }}
      </p>
      <p
        class="m-0 break-words text-[0.8125rem] text-crm-menu-text dark:text-crm-menu-text-dark"
      >
        {{ connectedInbox.name }}
      </p>
      <p
        v-if="whatsappInbox?.phone_number"
        class="m-0 text-[0.8125rem] text-crm-menu-text dark:text-crm-menu-text-dark"
      >
        {{ whatsappInbox.phone_number }}
      </p>
      <p class="m-0 text-xs text-crm-menu-text dark:text-crm-menu-text-dark">
        {{ t('ONBOARDING_WHATSAPP.AGENT_ASSIGNED') }}
      </p>
    </div>
    <div
      v-else-if="isAvailable"
      class="space-y-3 rounded-lg bg-ctl-raised p-3.5 shadow-ctl-raised"
    >
      <h2 class="m-0 flex items-center gap-2 text-sm font-medium">
        <ChannelIcon
          :inbox="{ channel_type: INBOX_TYPES.WHATSAPP }"
          use-brand-icon
          class="size-5"
        />{{ t('ONBOARDING_THREE.WHATSAPP_BUSINESS') }}
      </h2>
      <ul
        class="m-0 list-none space-y-2 p-0 text-[0.8125rem] text-crm-menu-text dark:text-crm-menu-text-dark"
        data-testid="connection-steps"
      >
        <li
          v-for="step in connectionSteps"
          :key="step.icon"
          class="flex items-start gap-2"
        >
          <span
            class="i-lucide-check mt-0.5 size-4 shrink-0 text-n-teal-11"
            aria-hidden="true"
          />{{ step.label }}
        </li>
      </ul>
      <AuthFeedback v-if="state === 'error'" error>
        {{ t('ONBOARDING_WHATSAPP.ERROR') }}
      </AuthFeedback>
      <AuthFeedback v-else-if="state === 'cancelled'">
        {{ t('ONBOARDING_WHATSAPP.CANCELLED') }}
      </AuthFeedback>
      <Button
        size="sm"
        class="w-full"
        intent="primary"
        :is-loading="isConnecting"
        :disabled="isConnecting || isSubmitting"
        data-testid="primary"
        @click="connectWhatsapp"
      >
        {{ buttonLabel }}
      </Button>
      <button
        type="button"
        :class="AUTH_COMPACT_LINK_CLASS"
        data-testid="connection-guide"
        @click="guideOpen = true"
      >
        {{ t('ONBOARDING_THREE.WHATSAPP_GUIDE') }}
      </button>
      <details
        v-if="isInitial && isMobile"
        class="group text-xs text-crm-menu-text dark:text-crm-menu-text-dark"
        data-testid="mobile-notice"
      >
        <summary
          class="flex min-h-8 cursor-pointer list-none items-center gap-1.5 [&::-webkit-details-marker]:hidden"
        >
          {{ t('ONBOARDING_WHATSAPP.MOBILE.TITLE') }}
          <span
            class="i-lucide-chevron-down size-3 shrink-0 transition-transform group-open:rotate-180"
            aria-hidden="true"
          />
        </summary>
        <I18nT
          keypath="ONBOARDING_WHATSAPP.MOBILE.NOTICE"
          tag="p"
          scope="global"
        >
          <template #code>
            <strong>{{ t('ONBOARDING_WHATSAPP.MOBILE.ENTER_CODE') }}</strong>
          </template>
        </I18nT>
        <button
          type="button"
          :class="AUTH_COMPACT_LINK_CLASS"
          data-testid="copy-link"
          :disabled="isCopying"
          @click="copyLink"
        >
          {{ t('ONBOARDING_WHATSAPP.MOBILE.COPY') }}
        </button>
        <AuthFeedback v-if="copyStatus" :error="copyFailed">
          {{ copyStatus }}
        </AuthFeedback>
      </details>
    </div>
    <p
      v-else
      role="status"
      class="text-[0.8125rem] text-crm-menu-text dark:text-crm-menu-text-dark"
    >
      {{ t('ONBOARDING_WHATSAPP.UNAVAILABLE') }}
    </p>
    <div
      v-if="metaTechProviderLive && isAvailable"
      class="mt-4"
      data-testid="header-meta-tech-provider"
    >
      <img
        :src="metaTechProviderBlack"
        alt="Meta Tech Provider"
        class="h-auto w-28 dark:hidden"
      /><img
        :src="metaTechProviderWhite"
        alt="Meta Tech Provider"
        class="hidden h-auto w-28 dark:block"
      />
    </div>
    <InboxChannelsDialog
      ref="channelsDialogRef"
      :inboxes="inboxes"
      onboarding-v2
      @connected="refetchInboxes"
    >
      <template #channels="{ channels, connect }">
        <p
          v-if="channels.length"
          class="mb-2 mt-5 text-[0.8125rem] text-crm-menu-text dark:text-crm-menu-text-dark"
        >
          {{ t('ONBOARDING_THREE.OTHER_CHANNELS') }}
        </p>
        <div
          v-if="channels.length"
          class="rounded-lg bg-ctl-raised p-1.5 shadow-ctl-raised"
        >
          <ChannelSelector
            v-for="channel in channels"
            :key="channel.type"
            :data-testid="`channel-${channel.type}`"
            :title="t(channel.labelKey)"
            :inbox="channel.inbox"
            :action-label="
              channel.connected
                ? t('ONBOARDING_THREE.CONNECTED')
                : t('ONBOARDING_THREE.CONNECT')
            "
            @click="connect(channel.type)"
          />
        </div>
      </template>
    </InboxChannelsDialog>
    <WhatsappGuideDialog v-if="guideOpen" @close="guideOpen = false" />
    <template #preview>
      <AssistantPreview
        :business-name="currentAccount.name"
        :business-type="
          currentAccount.custom_attributes?.business_type || 'other'
        "
        live
      />
    </template>
    <template #feedback>
      <AuthFeedback v-if="completionFailed" class="mb-2" error>
        {{ t('ONBOARDING_WHATSAPP.COMPLETION_ERROR') }}
      </AuthFeedback>
    </template>
    <template #footer>
      <Button
        v-if="connectedInbox"
        size="sm"
        intent="primary"
        :disabled="isSubmitting"
        :is-loading="isSubmitting"
        data-testid="primary"
        @click="completeOnboarding(false)"
      >
        {{
          isWebsiteInbox
            ? t('ONBOARDING_WHATSAPP.VIEW_CODE')
            : t('ONBOARDING_WHATSAPP.CONTINUE')
        }}
      </Button>
      <Button
        size="sm"
        intent="tertiary"
        :label="t('ONBOARDING_THREE.SKIP')"
        :disabled="isSubmitting"
        data-testid="skip"
        @click="completeOnboarding(true)"
      />
    </template>
  </OnboardingShell>
  <Spinner v-else class="m-auto motion-reduce:animate-none" :size="32" />
</template>
