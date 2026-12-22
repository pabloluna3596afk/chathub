<script setup>
import { computed, onMounted, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import { useRouter } from 'vue-router';
import { useAccount } from 'dashboard/composables/useAccount';
import { useStore } from 'dashboard/composables/store';
import OnboardingAPI from 'dashboard/api/onboarding';
import AuthField from 'v3/components/Auth/AuthField.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import AuthFeedback from 'v3/components/Auth/AuthFeedback.vue';
import { AUTH_FIELD_CLASS } from 'v3/components/Auth/authStyles';
import OnboardingShell from './shared/OnboardingShell.vue';
import AssistantPreview from './shared/AssistantPreview.vue';

const { t } = useI18n();
const store = useStore();
const router = useRouter();
const { currentAccount, accountId, finishOnboarding } = useAccount();
const name = ref('');
const tone = ref('friendly');
const tasks = ref(['questions', 'requests', 'information', 'handoff']);
const details = ref('');
const website = ref('');
const loading = ref(true);
const saving = ref(false);
const error = ref('');
const existingAssistant = ref(null);
const GOAL_MAX_LENGTH = 2000;
const active = computed(() =>
  Boolean(existingAssistant.value?.inbox_ids?.length)
);
const businessType = computed(
  () => currentAccount.value?.custom_attributes?.business_type || 'other'
);
const taskOptions = computed(() =>
  ['questions', 'requests', 'information', 'handoff'].map(id => ({
    id,
    label: t(`ONBOARDING_THREE.TASKS.${businessType.value}.${id}`),
  }))
);
const goal = computed(
  () =>
    [
      ...taskOptions.value
        .filter(option => tasks.value.includes(option.id))
        .map(option => option.label),
      details.value.trim(),
    ]
      .filter(Boolean)
      .join('. ') || t('ONBOARDING_THREE.DEFAULT_GOAL')
);
const next = async () => {
  await finishOnboarding({ onboarding_step: 'assistant' });
  await store.dispatch('setUser');
  await router.push({
    name: 'onboarding_inbox_setup',
    params: { accountId: accountId.value },
  });
};
const initialize = async () => {
  try {
    await store.dispatch('accounts/get');
    const { data } = await OnboardingAPI.getAssistant();
    if (data.available === false) {
      await next();
      return;
    }
    name.value =
      data.assistant?.name ||
      t('ONBOARDING_ASSISTANT.DEFAULT_NAME', {
        business: currentAccount.value.name,
      });
    existingAssistant.value = data.assistant;
    const saved = data.assistant?.config?.onboarding;
    tone.value = saved?.tone || 'friendly';
    tasks.value = saved?.tasks || (saved?.goal ? [] : tasks.value);
    details.value = saved?.details ?? (saved?.tasks ? '' : saved?.goal || '');
    website.value = currentAccount.value.custom_attributes?.website || '';
  } catch {
    error.value = t('ONBOARDING_THREE.LOAD_ERROR');
  } finally {
    loading.value = false;
  }
};
onMounted(initialize);
const save = async () => {
  if (saving.value || !name.value.trim() || goal.value.length > GOAL_MAX_LENGTH)
    return false;
  if (active.value) return existingAssistant.value;
  saving.value = true;
  error.value = '';
  try {
    const trimmedWebsite = website.value.trim();
    const normalizedWebsite =
      trimmedWebsite && !/^https?:\/\//i.test(trimmedWebsite)
        ? `https://${trimmedWebsite}`
        : trimmedWebsite;
    if (
      normalizedWebsite !==
      (currentAccount.value.custom_attributes?.website || '')
    ) {
      await store.dispatch('accounts/update', { website: normalizedWebsite });
    }
    const { data } = await OnboardingAPI.saveAssistant({
      name: name.value.trim(),
      goal: goal.value,
      tone: tone.value,
      tasks: tasks.value,
      details: details.value.trim(),
    });
    return data.assistant;
  } catch {
    error.value = t('ONBOARDING_THREE.SAVE_ERROR');
    return false;
  } finally {
    saving.value = false;
  }
};
const continueWithoutChanges = async () => {
  if (saving.value) return;
  saving.value = true;
  try {
    await next();
  } catch {
    error.value = t('ONBOARDING_THREE.CONNECTION_ERROR');
  } finally {
    saving.value = false;
  }
};
const continueOnboarding = async () => {
  const result = await save();
  if (result) await continueWithoutChanges();
};
const toggleTask = id => {
  tasks.value = tasks.value.includes(id)
    ? tasks.value.filter(value => value !== id)
    : [...tasks.value, id];
};
</script>

<template>
  <OnboardingShell
    :current="2"
    :title="t('ONBOARDING_THREE.ASSISTANT_TITLE')"
    :subtitle="t('ONBOARDING_THREE.ASSISTANT_SUBTITLE')"
    :back-to="{ name: 'onboarding_account_details', params: { accountId } }"
    :back-disabled="saving"
  >
    <p v-if="loading" role="status" class="text-sm text-n-slate-11">
      {{ t('ONBOARDING_AUTH.LOADING') }}
    </p>
    <form
      v-else
      id="assistant-form"
      class="space-y-5"
      @submit.prevent="continueOnboarding"
    >
      <AuthField
        id="assistant-name"
        v-model="name"
        :maxlength="268"
        :disabled="saving || active"
        :label="t('ONBOARDING_THREE.NAME')"
        required
      />
      <fieldset :disabled="saving || active">
        <legend class="mb-2 text-[0.8125rem]">
          {{ t('ONBOARDING_THREE.TONE') }}
        </legend>
        <div class="inline-flex rounded-lg bg-n-alpha-black2 p-0.5">
          <button
            v-for="option in ['friendly', 'professional', 'brief']"
            :key="option"
            type="button"
            class="min-h-8 rounded-md px-3 text-[0.8125rem] [@media(hover:none)]:min-h-11"
            :class="
              tone === option
                ? 'bg-n-solid-1 text-n-slate-12 shadow-sm dark:bg-n-solid-3'
                : 'text-n-slate-11'
            "
            :aria-pressed="tone === option"
            @click="tone = option"
          >
            {{ t(`ONBOARDING_ASSISTANT.TONES.${option}`) }}
          </button>
        </div>
      </fieldset>
      <fieldset :disabled="saving || active">
        <legend class="mb-2 text-[0.8125rem]">
          {{ t('ONBOARDING_THREE.HELP') }}
        </legend>
        <div class="flex flex-wrap gap-1.5">
          <button
            v-for="option in taskOptions"
            :key="option.id"
            type="button"
            class="flex min-h-8 items-center gap-1.5 rounded-md border border-n-weak px-2.5 text-start text-[0.8125rem] [@media(hover:none)]:min-h-11"
            :class="
              tasks.includes(option.id)
                ? 'bg-n-solid-1 text-n-slate-12 dark:bg-n-solid-3'
                : 'text-n-slate-11'
            "
            :aria-pressed="tasks.includes(option.id)"
            @click="toggleTask(option.id)"
          >
            <span
              v-if="tasks.includes(option.id)"
              class="i-lucide-check size-3 text-n-brand"
              aria-hidden="true"
            />{{ option.label }}
          </button>
        </div>
      </fieldset>
      <details class="text-[0.8125rem]">
        <summary class="min-h-8 cursor-pointer text-n-slate-11">
          {{ t('ONBOARDING_THREE.MORE_DETAILS') }}
        </summary>
        <div class="mt-3 space-y-4">
          <AuthField
            id="assistant-website"
            v-model="website"
            :disabled="saving || active"
            :label="t('ONBOARDING_THREE.WEBSITE')"
            autocomplete="url"
            inputmode="url"
          />
          <label class="block space-y-2">
            <span class="block">{{ t('ONBOARDING_THREE.DETAILS') }}</span>
            <textarea
              v-model="details"
              :class="AUTH_FIELD_CLASS"
              rows="3"
              :maxlength="GOAL_MAX_LENGTH"
              :disabled="saving || active"
            />
          </label>
        </div>
      </details>
      <AuthFeedback v-if="goal.length > GOAL_MAX_LENGTH" error>
        {{ t('ONBOARDING_THREE.GOAL_TOO_LONG') }}
      </AuthFeedback>
    </form>
    <template #preview>
      <AssistantPreview
        :business-name="currentAccount.name"
        :business-type="businessType"
        :assistant-name="name"
        :tone="tone"
        :tasks="tasks"
        live
        :prepare="save"
      />
    </template>
    <template #footer>
      <AuthFeedback v-if="error" error>{{ error }}</AuthFeedback>
      <Button
        v-if="!loading"
        intent="primary"
        :is-loading="saving"
        :disabled="saving || !name.trim() || goal.length > GOAL_MAX_LENGTH"
        form="assistant-form"
        type="submit"
        data-testid="continue"
      >
        {{ t('ONBOARDING_NEXT.CONTINUE') }}
      </Button>
      <button
        v-if="error || goal.length > GOAL_MAX_LENGTH"
        type="button"
        class="min-h-11 text-sm text-n-slate-11 underline"
        :disabled="saving"
        data-testid="continue-without-changes"
        @click="continueWithoutChanges"
      >
        {{ t('ONBOARDING_THREE.CONTINUE_WITHOUT_CHANGES') }}
      </button>
    </template>
  </OnboardingShell>
</template>
