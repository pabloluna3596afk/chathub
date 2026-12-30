<script setup>
import { computed, inject, reactive, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { useStore } from 'dashboard/composables/store';
import { useAdmin } from 'dashboard/composables/useAdmin';
import { useBranding } from 'shared/composables/useBranding';

import IntegrationCard from 'dashboard/components-next/integration-card/IntegrationCard.vue';
import Input from 'dashboard/components-next/input/Input.vue';
import ComboBox from 'dashboard/components-next/combobox/ComboBox.vue';
import SaveBar from 'dashboard/components-next/SaveBar.vue';
import { useFormSave } from 'dashboard/composables/useFormSave';

const props = defineProps({
  activePortal: { type: Object, required: true },
  isFetching: { type: Boolean, default: false },
});

const emit = defineEmits(['updatePortalConfiguration']);

const { t } = useI18n();
const store = useStore();
const persistPortal = inject('persistPortalSettings', null);
const { isAdmin } = useAdmin();
const { replaceInstallationName } = useBranding();

// Provider keys and formats, mirroring Portal::ANALYTICS_CONFIG_FORMATS. Admin-only
// (also enforced on the backend) since these inject tracking scripts into public pages.
const ANALYTICS_PROVIDERS = [
  {
    key: 'gtm_container_id',
    i18nKey: 'GTM',
    icon: 'i-logos-google-tag-manager',
    format: /^GTM-[A-Z0-9]+$/,
  },
  {
    key: 'ga4_measurement_id',
    i18nKey: 'GA4',
    icon: 'i-logos-google-analytics',
    format: /^G-[A-Z0-9]+$/,
  },
  {
    key: 'hotjar_site_id',
    i18nKey: 'HOTJAR',
    icon: 'i-logos-hotjar-icon',
    format: /^\d+$/,
  },
  {
    key: 'plausible_domain',
    i18nKey: 'PLAUSIBLE',
    icon: 'i-woot-plausible',
    format: /^[a-z0-9]([a-z0-9.-]*[a-z0-9])?$/i,
  },
  {
    key: 'amplitude_api_key',
    i18nKey: 'AMPLITUDE',
    icon: 'i-logos-amplitude-icon',
    format: /^[a-z0-9]+$/i,
  },
  {
    key: 'clarity_project_id',
    i18nKey: 'CLARITY',
    icon: 'i-woot-microsoft-clarity',
    format: /^[a-z0-9]+$/i,
  },
  {
    key: 'meta_pixel_id',
    i18nKey: 'META_PIXEL',
    icon: 'i-logos-meta-icon',
    format: /^\d+$/,
  },
];

const portalConfig = computed(() => props.activePortal?.config || {});

const liveChatWidgets = computed(() => {
  const widgetOptions = store.getters['inboxes/getInboxes']
    .filter(inbox => inbox.channel_type === 'Channel::WebWidget')
    .map(inbox => ({ value: inbox.id, label: inbox.name }));

  return [
    {
      value: '',
      label: t(
        'HELP_CENTER.PORTAL_SETTINGS.INTEGRATIONS.LIVE_CHAT.NONE_OPTION'
      ),
    },
    ...widgetOptions,
  ];
});

const state = reactive({
  liveChatWidgetInboxId: '',
  ...Object.fromEntries(ANALYTICS_PROVIDERS.map(({ key }) => [key, ''])),
});

const resetFromPortal = () => {
  state.liveChatWidgetInboxId = props.activePortal?.inbox?.id || '';
  ANALYTICS_PROVIDERS.forEach(({ key }) => {
    state[key] = portalConfig.value.analytics?.[key] || '';
  });
};

const liveChatTitle = computed(() =>
  replaceInstallationName(
    t('HELP_CENTER.PORTAL_SETTINGS.INTEGRATIONS.LIVE_CHAT.TITLE')
  )
);

const trimmedAnalyticsValues = computed(() =>
  Object.fromEntries(
    ANALYTICS_PROVIDERS.map(({ key }) => [key, state[key].trim()])
  )
);

const invalidAnalyticsKeys = computed(() =>
  ANALYTICS_PROVIDERS.filter(({ key, format }) => {
    const value = trimmedAnalyticsValues.value[key];
    return value !== '' && !format.test(value);
  }).map(({ key }) => key)
);

const isInvalid = key => invalidAnalyticsKeys.value.includes(key);

function handleSave() {
  if (props.isFetching) return false;
  if (invalidAnalyticsKeys.value.length) return false;
  const analytics = Object.fromEntries(
    Object.entries(trimmedAnalyticsValues.value).filter(([, value]) => value)
  );
  const payload = {
    id: props.activePortal.id,
    slug: props.activePortal.slug,
    inbox_id: state.liveChatWidgetInboxId,
    config: { analytics },
  };
  if (persistPortal) return persistPortal(payload);
  emit('updatePortalConfiguration', payload);
  return false;
}
const formSave = useFormSave({
  read: () => state,
  restore: saved => Object.assign(state, saved),
  persist: () => handleSave(),
  errorMessage: () =>
    t('HELP_CENTER.PORTAL_SETTINGS.API.UPDATE_PORTAL.ERROR_MESSAGE'),
  label: () => t('HELP_CENTER.PORTAL_SETTINGS.NAV.INTEGRATIONS'),
});

watch(
  () => props.activePortal,
  () => {
    if (!formSave.hasChanges.value) {
      resetFromPortal();
      formSave.accept();
    }
  },
  { immediate: true, deep: true }
);
</script>

<template>
  <div class="flex flex-col w-full gap-6">
    <div class="flex flex-col gap-2">
      <h6 class="text-base font-medium text-n-slate-12">
        {{ t('HELP_CENTER.PORTAL_SETTINGS.INTEGRATIONS.HEADER') }}
      </h6>
      <span class="text-sm text-n-slate-11">
        {{ t('HELP_CENTER.PORTAL_SETTINGS.INTEGRATIONS.DESCRIPTION') }}
      </span>
    </div>

    <IntegrationCard
      icon="i-lucide-messages-square"
      :title="liveChatTitle"
      :description="
        t('HELP_CENTER.PORTAL_SETTINGS.INTEGRATIONS.LIVE_CHAT.DESCRIPTION')
      "
    >
      <ComboBox
        v-model="state.liveChatWidgetInboxId"
        :options="liveChatWidgets"
        :placeholder="
          t('HELP_CENTER.PORTAL_SETTINGS.INTEGRATIONS.LIVE_CHAT.PLACEHOLDER')
        "
        class="[&>div>button:not(.focused)]:!outline-n-weak"
      />
    </IntegrationCard>

    <template v-if="isAdmin">
      <IntegrationCard
        v-for="provider in ANALYTICS_PROVIDERS"
        :key="provider.key"
        :icon="provider.icon"
        :title="
          t(
            `HELP_CENTER.PORTAL_SETTINGS.INTEGRATIONS.${provider.i18nKey}.TITLE`
          )
        "
        :description="
          t(
            `HELP_CENTER.PORTAL_SETTINGS.INTEGRATIONS.${provider.i18nKey}.DESCRIPTION`
          )
        "
      >
        <Input
          v-model="state[provider.key]"
          :placeholder="
            t(
              `HELP_CENTER.PORTAL_SETTINGS.INTEGRATIONS.${provider.i18nKey}.PLACEHOLDER`
            )
          "
          :message="
            isInvalid(provider.key)
              ? t(
                  `HELP_CENTER.PORTAL_SETTINGS.INTEGRATIONS.${provider.i18nKey}.INVALID`
                )
              : t(
                  `HELP_CENTER.PORTAL_SETTINGS.INTEGRATIONS.${provider.i18nKey}.HELP`
                )
          "
          :message-type="isInvalid(provider.key) ? 'error' : 'info'"
        />
      </IntegrationCard>
    </template>

    <SaveBar
      v-if="!formSave.managed"
      :has-changes="formSave.hasChanges.value"
      :saving="formSave.saving.value"
      :error="formSave.error.value"
      @save="formSave.save"
      @discard="formSave.discard"
    />
  </div>
</template>
