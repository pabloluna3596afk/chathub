<script setup>
import { ref, computed, onMounted } from 'vue';
import { useVuelidate } from '@vuelidate/core';
import { required } from '@vuelidate/validators';
import { useI18n } from 'vue-i18n';
import { useRouter } from 'vue-router';
import { useAlert, useTrack } from 'dashboard/composables';
import { ONBOARDING_EVENTS } from 'dashboard/helper/AnalyticsHelper/events';
import { useAccount } from 'dashboard/composables/useAccount';
import { useStore } from 'dashboard/composables/store';
import countries from 'shared/constants/countries';
import OnboardingShell from './shared/OnboardingShell.vue';
import AssistantPreview from './shared/AssistantPreview.vue';
import AuthField from 'v3/components/Auth/AuthField.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import { AUTH_COMPACT_PRIMARY_BUTTON_CLASS } from 'v3/components/Auth/authStyles';
import AuthChoiceCard from 'v3/components/Auth/AuthChoiceCard.vue';
import AuthFeedback from 'v3/components/Auth/AuthFeedback.vue';
import OnboardingFormSelect from './account-details/OnboardingFormSelect.vue';
import { useAccountEnrichment } from './account-details/useAccountEnrichment';
import { businessTimezoneOptions } from './account-details/timezoneOptions';

const { t, locale: interfaceLocale } = useI18n();
const router = useRouter();
const store = useStore();
const { accountId, currentAccount, finishOnboarding } = useAccount();

const CURRENT_STEP = 1;
const changingLocation = ref(false);
// The shared phone-country list still contains the retired Netherlands Antilles code.
const RETIRED_COUNTRY_CODE = 'AN';
const STEP_ROUTES = {
  inbox_setup: 'onboarding_inbox_setup',
  assistant: 'onboarding_assistant',
};
const name = ref('');
const businessType = ref('');
const country = ref('');
const website = ref('');
const locale = ref('');
const timezone = ref('');
const isSubmitting = ref(false);
const submitError = ref('');
const { isEnriching, getChangedFields } = useAccountEnrichment({
  name,
  businessType,
  country,
  locale,
  website,
  timezone,
});

const v$ = useVuelidate(
  { name: { required }, businessType: { required } },
  { name, businessType }
);
const businessTypeOptions = computed(() => [
  {
    value: 'appointments',
    label: t('ONBOARDING_NEXT.BUSINESS_TYPES.appointments'),
    description: t('ONBOARDING_NEXT.BUSINESS_DESCRIPTIONS.appointments'),
    icon: 'i-lucide-calendar',
  },
  {
    value: 'commerce',
    label: t('ONBOARDING_NEXT.BUSINESS_TYPES.commerce'),
    description: t('ONBOARDING_NEXT.BUSINESS_DESCRIPTIONS.commerce'),
    icon: 'i-lucide-store',
  },
  {
    value: 'services',
    label: t('ONBOARDING_NEXT.BUSINESS_TYPES.services'),
    description: t('ONBOARDING_NEXT.BUSINESS_DESCRIPTIONS.services'),
    icon: 'i-lucide-briefcase',
  },
  {
    value: 'other',
    label: t('ONBOARDING_NEXT.BUSINESS_TYPES.other'),
    description: t('ONBOARDING_NEXT.BUSINESS_DESCRIPTIONS.other'),
    icon: 'i-lucide-sparkles',
  },
]);
const languageOptions = computed(() => [
  { value: 'es', label: t('ONBOARDING_NEXT.LANGUAGES.ES') },
  { value: 'en', label: t('ONBOARDING_NEXT.LANGUAGES.EN') },
]);
const countryOptions = computed(() => {
  const languageTag = interfaceLocale.value.replace('_', '-');
  const names = new Intl.DisplayNames([languageTag], {
    type: 'region',
  });
  return countries
    .filter(({ id }) => id !== RETIRED_COUNTRY_CODE)
    .map(({ id }) => ({ value: id, label: names.of(id) }))
    .sort((a, b) => a.label.localeCompare(b.label, languageTag));
});
const timezoneOptions = computed(() =>
  businessTimezoneOptions(timezone.value, interfaceLocale.value)
);
const locationSummary = computed(() =>
  [
    countryOptions.value.find(option => option.value === country.value)?.label,
    languageOptions.value.find(option => option.value === locale.value)?.label,
    timezone.value &&
      `${timezone.value.split('/').pop().replace(/_/g, ' ')} (${new Intl.DateTimeFormat(interfaceLocale.value, { timeZone: timezone.value, timeZoneName: 'shortOffset' }).formatToParts(new Date()).find(part => part.type === 'timeZoneName').value})`,
  ]
    .filter(Boolean)
    .join(' · ')
);
const hasLocation = computed(
  () => country.value && locale.value && timezone.value
);
const submitLabel = computed(() => {
  if (isEnriching.value) return t('ONBOARDING_NEXT.SETTING_UP');
  if (isSubmitting.value) return t('ONBOARDING_NEXT.SAVING');
  return t('ONBOARDING_NEXT.CONTINUE');
});

onMounted(() => useTrack(ONBOARDING_EVENTS.ACCOUNT_DETAILS_VISITED));

const handleSubmit = async () => {
  if (isEnriching.value || isSubmitting.value) return;
  v$.value.$touch();
  if (v$.value.$invalid) {
    document
      .querySelector(
        v$.value.name.$error ? '#business-name' : '[name=business_type]'
      )
      ?.focus();
    return;
  }

  const fieldsChanged = getChangedFields();
  const trimmedWebsite = website.value.trim();
  const websiteUrl =
    trimmedWebsite && !/^https?:\/\//i.test(trimmedWebsite)
      ? `https://${trimmedWebsite}`
      : trimmedWebsite;

  isSubmitting.value = true;
  submitError.value = '';
  try {
    await finishOnboarding({
      name: name.value.trim(),
      business_type: businessType.value,
      country: country.value,
      locale: locale.value,
      timezone: timezone.value,
      website: websiteUrl,
      onboarding_step: 'account_details',
      review: ['assistant', 'inbox_setup'].includes(
        currentAccount.value?.custom_attributes?.onboarding_step
      ),
    });
    useTrack(ONBOARDING_EVENTS.ACCOUNT_DETAILS_COMPLETED, {
      has_enriched_data: Boolean(
        currentAccount.value?.custom_attributes?.brand_info
      ),
      fields_changed: fieldsChanged,
      business_type: businessType.value,
    });
    useAlert(t('ONBOARDING_NEXT.SUCCESS'));

    const nextStep = currentAccount.value?.custom_attributes?.onboarding_step;
    await store.dispatch('setUser');
    if (STEP_ROUTES[nextStep]) {
      router.push({
        name: STEP_ROUTES[nextStep],
        params: { accountId: accountId.value },
      });
    } else {
      router.push({ name: 'home', params: { accountId: accountId.value } });
    }
  } catch {
    submitError.value = t('ONBOARDING_NEXT.ERROR');
    useAlert(t('ONBOARDING_NEXT.ERROR'));
  } finally {
    isSubmitting.value = false;
  }
};
</script>

<template>
  <OnboardingShell
    :current="CURRENT_STEP"
    :title="t('ONBOARDING_NEXT.TITLE')"
    :subtitle="t('ONBOARDING_NEXT.SUBTITLE')"
  >
    <form
      id="business-details-form"
      class="space-y-3.5"
      novalidate
      @submit.prevent="handleSubmit"
    >
      <AuthField
        id="business-name"
        v-model="name"
        compact
        name="name"
        autocomplete="organization"
        required
        :label="t('ONBOARDING_NEXT.FIELDS.NAME')"
        :error="v$.name.$error ? t('ONBOARDING_NEXT.NAME_REQUIRED') : ''"
        @blur="v$.name.$touch"
      />
      <fieldset
        role="radiogroup"
        aria-labelledby="business-type-label"
        :aria-invalid="v$.businessType.$error"
      >
        <legend
          id="business-type-label"
          class="mb-1 text-[0.8125rem] leading-[1.125rem]"
        >
          {{ t('ONBOARDING_NEXT.FIELDS.BUSINESS_TYPE') }}
        </legend>
        <div class="grid grid-cols-1 gap-2 sm:grid-cols-2">
          <AuthChoiceCard
            v-for="(option, index) in businessTypeOptions"
            :key="option.value"
            v-model="businessType"
            name="business_type"
            compact
            required
            v-bind="option"
            :first="index === 0"
            :invalid="v$.businessType.$error"
          />
        </div>
        <AuthFeedback
          v-if="v$.businessType.$error"
          id="business-type-error"
          class="mt-2"
          error
        >
          {{ t('ONBOARDING_NEXT.BUSINESS_TYPE_REQUIRED') }}
        </AuthFeedback>
      </fieldset>
      <div class="text-[0.8125rem]">
        <div class="flex flex-wrap items-center gap-x-2 gap-y-1">
          <p
            v-if="hasLocation"
            class="m-0 text-crm-menu-text dark:text-crm-menu-text-dark"
          >
            {{ locationSummary }}
          </p>
          <button
            v-if="hasLocation"
            type="button"
            class="min-h-8 text-n-brand underline [@media(hover:none)]:min-h-11"
            :aria-expanded="changingLocation"
            aria-controls="location-fields"
            @click="changingLocation = !changingLocation"
          >
            {{ t('ONBOARDING_LAYOUT.CHANGE') }}
          </button>
        </div>
        <div
          v-show="changingLocation || !hasLocation"
          id="location-fields"
          class="mt-3 space-y-3"
        >
          <div class="grid grid-cols-1 gap-3 sm:grid-cols-2">
            <OnboardingFormSelect
              v-model="country"
              :label="t('ONBOARDING_NEXT.FIELDS.COUNTRY')"
              :options="countryOptions"
              :placeholder="t('ONBOARDING_NEXT.PLACEHOLDERS.SELECT_COUNTRY')"
              show-search
              allow-deselect
            />
            <OnboardingFormSelect
              v-model="locale"
              :label="t('ONBOARDING_NEXT.FIELDS.LANGUAGE')"
              :options="languageOptions"
              :placeholder="t('ONBOARDING_NEXT.PLACEHOLDERS.SELECT_LANGUAGE')"
            />
          </div>
          <OnboardingFormSelect
            v-model="timezone"
            :label="t('ONBOARDING_NEXT.FIELDS.TIMEZONE')"
            :options="timezoneOptions"
            :placeholder="t('ONBOARDING_NEXT.PLACEHOLDERS.SELECT_TIMEZONE')"
            show-search
          />
        </div>
      </div>
    </form>
    <template #preview>
      <AssistantPreview
        data-testid="business-preview"
        :business-name="name"
        :business-type="businessType || 'other'"
      />
    </template>
    <template #footer>
      <AuthFeedback v-if="submitError" error>{{ submitError }}</AuthFeedback>
      <Button
        size="sm"
        :class="AUTH_COMPACT_PRIMARY_BUTTON_CLASS"
        intent="primary"
        type="submit"
        form="business-details-form"
        :is-loading="isSubmitting || isEnriching"
        :aria-busy="isSubmitting || isEnriching"
        :disabled="isSubmitting || isEnriching"
        class="md:!w-auto"
        data-testid="continue"
      >
        {{ submitLabel }}
      </Button>
    </template>
  </OnboardingShell>
</template>
