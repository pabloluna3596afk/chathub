<script setup>
import { useVuelidate } from '@vuelidate/core';
import { required } from '@vuelidate/validators';
import { computed, ref, reactive, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { useStore, useMapGetter } from 'dashboard/composables/store';
import SaveBar from 'dashboard/components-next/SaveBar.vue';
import { useAlert } from 'dashboard/composables';
import { useUISettings } from 'dashboard/composables/useUISettings';
import { useConfig } from 'dashboard/composables/useConfig';
import { useAccount } from 'dashboard/composables/useAccount';
import WithLabel from 'v3/components/Form/WithLabel.vue';
import NextInput from 'next/input/Input.vue';
import BaseSettingsHeader from '../components/BaseSettingsHeader.vue';
import AccountId from './components/AccountId.vue';
import BuildInfo from './components/BuildInfo.vue';
import AccountDelete from './components/AccountDelete.vue';
import SectionLayout from './components/SectionLayout.vue';
import ComboBox from 'dashboard/components-next/combobox/ComboBox.vue';
import { accountTimeZoneOptions } from 'dashboard/helper/timeZoneOptions';

const { t, locale: activeLocale } = useI18n();
const store = useStore();
const { uiSettings } = useUISettings();
const { enabledLanguages } = useConfig();
const { currentAccount } = useAccount();
const uiFlags = useMapGetter('accounts/getUIFlags');
const isOnChatwootCloud = useMapGetter('globalConfig/isOnChatwootCloud');
const form = reactive({
  name: '',
  locale: 'en',
  domain: '',
  supportEmail: '',
  reportingTimezone: '',
});
const initialSnapshot = ref('');
const saveError = ref('');
const isUpdating = computed(() => uiFlags.value.isUpdating);
const snapshot = () => JSON.stringify(form);
const hasChanges = computed(
  () => initialSnapshot.value !== '' && snapshot() !== initialSnapshot.value
);
watch(snapshot, () => {
  saveError.value = '';
});
const v$ = useVuelidate({ name: { required }, locale: { required } }, form);
const languagesSortedByCode = computed(() =>
  [...enabledLanguages].sort((a, b) =>
    a.iso_639_1_code.localeCompare(b.iso_639_1_code)
  )
);
const featureInboundEmailEnabled = computed(
  () => !!currentAccount.value?.features?.inbound_emails
);
const featureCustomReplyDomainEnabled = computed(
  () =>
    featureInboundEmailEnabled.value &&
    !!currentAccount.value?.features?.custom_reply_domain
);
const featureCustomReplyEmailEnabled = computed(
  () =>
    featureInboundEmailEnabled.value &&
    !!currentAccount.value?.features?.custom_reply_email
);
const timeZoneOptions = computed(() =>
  accountTimeZoneOptions(form.reportingTimezone)
);
const initializeAccount = () => {
  const { name, locale, domain, support_email, reporting_timezone } =
    currentAccount.value;
  Object.assign(form, {
    name,
    locale,
    domain,
    supportEmail: support_email,
    reportingTimezone: reporting_timezone,
  });
  initialSnapshot.value = snapshot();
  saveError.value = '';
  v$.value.$reset();
};
watch(
  () => currentAccount.value?.id,
  id => {
    if (id) initializeAccount();
  },
  { immediate: true }
);
const updateAccount = async () => {
  if (isUpdating.value || !hasChanges.value) return;
  if (!(await v$.value.$validate())) return;
  const submitted = snapshot();
  saveError.value = '';
  try {
    await store.dispatch('accounts/update', {
      locale: form.locale,
      name: form.name,
      domain: form.domain,
      support_email: form.supportEmail,
      reporting_timezone: form.reportingTimezone,
    });
    initialSnapshot.value = submitted;
    activeLocale.value = uiSettings.value?.locale || form.locale;
    useAlert(t('GENERAL_SETTINGS.UPDATE.SUCCESS'));
  } catch {
    saveError.value = t('GENERAL_SETTINGS.UPDATE.ERROR');
  }
};
</script>

<template>
  <div
    class="flex min-h-full flex-col w-full max-w-2xl ltr:mr-auto rtl:ml-auto"
  >
    <BaseSettingsHeader :title="$t('GENERAL_SETTINGS.TITLE')" class="py-3.5" />
    <div class="flex-grow flex-shrink min-w-0 mt-3">
      <SectionLayout
        :title="$t('GENERAL_SETTINGS.FORM.GENERAL_SECTION.TITLE')"
        :description="$t('GENERAL_SETTINGS.FORM.GENERAL_SECTION.NOTE')"
        class="!pt-0"
      >
        <form
          v-if="!uiFlags.isFetchingItem"
          class="grid gap-3 [&_label]:!mb-0 [&_label]:!text-[0.8125rem] [&_input]:!h-8 [&_input]:!px-3 [&_select]:!h-8 [&_select]:!py-1"
          @submit.prevent="updateAccount"
        >
          <fieldset :disabled="isUpdating" :inert="isUpdating" class="contents">
            <WithLabel
              class="!space-y-1.5"
              name="account-name"
              :has-error="v$.name.$error"
              :label="$t('GENERAL_SETTINGS.FORM.NAME.LABEL')"
              :error-message="$t('GENERAL_SETTINGS.FORM.NAME.ERROR')"
            >
              <NextInput
                id="account-name"
                v-model="form.name"
                type="text"
                class="w-full"
                :placeholder="$t('GENERAL_SETTINGS.FORM.NAME.PLACEHOLDER')"
                @blur="v$.name.$touch"
              />
            </WithLabel>
            <WithLabel
              class="!space-y-1.5"
              name="site-language"
              :has-error="v$.locale.$error"
              :label="$t('GENERAL_SETTINGS.FORM.LANGUAGE.LABEL')"
              :error-message="$t('GENERAL_SETTINGS.FORM.LANGUAGE.ERROR')"
            >
              <select
                id="site-language"
                v-model="form.locale"
                class="!mb-0 text-sm"
              >
                <option
                  v-for="lang in languagesSortedByCode"
                  :key="lang.iso_639_1_code"
                  :value="lang.iso_639_1_code"
                >
                  {{ lang.name }}
                </option>
              </select>
            </WithLabel>
            <WithLabel
              class="!space-y-1.5"
              name="reporting-timezone"
              :label="$t('GENERAL_SETTINGS.FORM.TIMEZONE.LABEL')"
            >
              <ComboBox
                v-model="form.reportingTimezone"
                :aria-label="$t('GENERAL_SETTINGS.FORM.TIMEZONE.LABEL')"
                :options="timeZoneOptions"
                :placeholder="$t('GENERAL_SETTINGS.FORM.TIMEZONE.LABEL')"
                class="[&>div>button]:!bg-n-alpha-black2"
              />
              <template #help>
                {{ $t('GENERAL_SETTINGS.FORM.TIMEZONE.NOTE') }}
              </template>
            </WithLabel>
            <WithLabel
              v-if="featureCustomReplyDomainEnabled"
              class="!space-y-1.5"
              name="custom-domain"
              :label="$t('GENERAL_SETTINGS.FORM.DOMAIN.LABEL')"
            >
              <NextInput
                id="custom-domain"
                v-model="form.domain"
                type="text"
                class="w-full"
                :placeholder="$t('GENERAL_SETTINGS.FORM.DOMAIN.PLACEHOLDER')"
              />
              <template #help>
                {{
                  featureInboundEmailEnabled &&
                  $t('GENERAL_SETTINGS.FORM.FEATURES.INBOUND_EMAIL_ENABLED')
                }}

                {{
                  featureCustomReplyDomainEnabled &&
                  $t(
                    'GENERAL_SETTINGS.FORM.FEATURES.CUSTOM_EMAIL_DOMAIN_ENABLED'
                  )
                }}
              </template>
            </WithLabel>
            <WithLabel
              v-if="featureCustomReplyEmailEnabled"
              class="!space-y-1.5"
              name="support-email"
              :label="$t('GENERAL_SETTINGS.FORM.SUPPORT_EMAIL.LABEL')"
            >
              <NextInput
                id="support-email"
                v-model="form.supportEmail"
                type="text"
                class="w-full"
                :placeholder="
                  $t('GENERAL_SETTINGS.FORM.SUPPORT_EMAIL.PLACEHOLDER')
                "
              />
            </WithLabel>
          </fieldset>
        </form>
      </SectionLayout>

      <woot-loading-state v-if="uiFlags.isFetchingItem" />
    </div>
    <AccountId />
    <div v-if="!uiFlags.isFetchingItem && isOnChatwootCloud">
      <AccountDelete />
    </div>
    <BuildInfo />
    <SaveBar
      :has-changes="hasChanges"
      :saving="isUpdating"
      :error="saveError"
      @save="updateAccount"
      @discard="initializeAccount"
    />
  </div>
</template>
