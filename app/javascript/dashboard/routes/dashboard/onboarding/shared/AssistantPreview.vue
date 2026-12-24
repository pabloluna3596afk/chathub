<script setup>
import { computed, onMounted, ref, shallowRef } from 'vue';
import { useI18n } from 'vue-i18n';
import OnboardingAPI from 'dashboard/api/onboarding';
import CaptainAssistant from 'dashboard/api/captain/assistant';
import {
  PLAYGROUND_MESSAGE_LIMIT,
  usePlaygroundUsage,
} from 'dashboard/components-next/captain/assistant/usePlaygroundUsage';
import Button from 'dashboard/components-next/button/Button.vue';
import Input from 'dashboard/components-next/input/Input.vue';

const props = defineProps({
  businessName: { type: String, default: '' },
  businessType: { type: String, default: 'other' },
  assistantName: { type: String, default: '' },
  tone: { type: String, default: '' },
  tasks: { type: Array, default: null },
  live: Boolean,
  prepare: { type: Function, default: null },
});
const { t } = useI18n();
const { remaining, update, handleError } = usePlaygroundUsage();
const savedAssistant = ref(null);
// Kept as a function: the account language can load after the reason is known.
const reason = shallowRef(null);
const unavailable = computed(() => reason.value?.() || '');
const question = ref('');
const messages = ref([]);
const sending = ref(false);
const loading = ref(false);
const name = computed(
  () =>
    props.assistantName ||
    savedAssistant.value?.name ||
    t('ONBOARDING_ASSISTANT.DEFAULT_NAME', {
      business: props.businessName || t('ONBOARDING_LAYOUT.YOUR_BUSINESS'),
    })
);
const selectedTone = computed(
  () =>
    props.tone || savedAssistant.value?.config?.onboarding?.tone || 'friendly'
);
const selectedTasks = computed(
  () => props.tasks || savedAssistant.value?.config?.onboarding?.tasks
);
const sample = computed(() =>
  selectedTasks.value && !selectedTasks.value.includes('requests')
    ? t('ONBOARDING_THREE.DEFAULT_GOAL')
    : t(`ONBOARDING_THREE.SAMPLES.${props.businessType}.${selectedTone.value}`)
);
const testsLeft = computed(() => {
  const usage = remaining.value;
  if (!usage || usage.daily_total === null) return null;
  return usage.plan_kind !== 'free' && usage.daily_remaining > 0
    ? usage.daily_remaining
    : usage.plan_remaining;
});
const quotaEmpty = computed(
  () => remaining.value?.uses_plan_pool && remaining.value.plan_remaining <= 0
);
const blocked = computed(() => Boolean(unavailable.value) || quotaEmpty.value);
const load = async () => {
  loading.value = true;
  try {
    const { data } = await OnboardingAPI.getAssistant();
    savedAssistant.value = data.assistant;
    if (data.available === false)
      reason.value = () => t('ONBOARDING_THREE.NO_CAPTAIN');
    else if (!data.assistant)
      reason.value = () => t('ONBOARDING_THREE.TEST_NOT_READY');
    else if (data.assistant.paused_reason)
      reason.value = () =>
        t(`ONBOARDING_THREE.TEST_PAUSED.${data.assistant.paused_reason}`);
    else {
      const usage = await CaptainAssistant.playgroundUsage(data.assistant.id);
      update(usage.data);
    }
  } catch {
    reason.value = () => t('ONBOARDING_THREE.TEST_LOAD_ERROR');
  } finally {
    loading.value = false;
  }
};
onMounted(() => {
  if (props.live) load();
});
const send = async () => {
  if (sending.value || loading.value || blocked.value || !question.value.trim())
    return;
  sending.value = true;
  try {
    const assistant = props.prepare
      ? await props.prepare()
      : savedAssistant.value;
    if (!assistant) {
      reason.value = () => t('ONBOARDING_THREE.TEST_NOT_READY');
      return;
    }
    const content = question.value.trim();
    const history = [...messages.value, { role: 'user', content }];
    const { data } = await CaptainAssistant.playground({
      assistantId: assistant.id,
      messageContent: content,
      messageHistory: history,
    });
    update(data);
    if (data.error || !data.response) {
      reason.value = () => t('ONBOARDING_THREE.TEST_ERROR');
      return;
    }
    messages.value = [
      ...history,
      { role: 'assistant', content: data.response },
    ];
    question.value = '';
  } catch (error) {
    const message = handleError(error);
    reason.value = () => message || t('ONBOARDING_THREE.TEST_ERROR');
  } finally {
    sending.value = false;
  }
};
</script>

<template>
  <section
    class="overflow-hidden rounded-xl border border-crm-menu-border bg-crm-menu-light text-[0.8125rem] dark:border-crm-menu-border-dark dark:bg-crm-menu-dark"
  >
    <header class="flex items-center gap-2.5 px-3.5 py-3">
      <span
        class="flex size-8 shrink-0 items-center justify-center rounded-lg bg-n-alpha-black2"
      >
        <span
          class="i-woot-captain size-5 shrink-0 text-n-brand"
          aria-hidden="true"
        />
      </span>
      <div class="min-w-0">
        <p class="m-0 break-words font-medium">{{ name }}</p>
        <p class="m-0 text-xs text-crm-menu-text dark:text-crm-menu-text-dark">
          {{ t('ONBOARDING_THREE.PREVIEW_SUBTITLE') }}
        </p>
      </div>
    </header>
    <div
      class="flex min-h-56 flex-col gap-2 bg-n-slate-2 px-3.5 py-3"
      role="log"
      :aria-label="t('ONBOARDING_LAYOUT.PREVIEW')"
      aria-live="polite"
    >
      <template v-if="!messages.length">
        <p class="m-0 text-xs text-crm-menu-text dark:text-crm-menu-text-dark">
          {{ t('ONBOARDING_THREE.SAMPLE_LABEL') }}
        </p>
        <p
          class="m-0 max-w-[90%] self-start rounded-lg bg-n-solid-1 px-2.5 py-2 dark:bg-n-solid-3"
        >
          {{ t('ONBOARDING_THREE.GREETING', { name }) }}
        </p>
        <p
          class="m-0 max-w-[90%] self-end rounded-lg bg-n-teal-3 px-2.5 py-2 text-n-teal-12"
        >
          {{ t(`ONBOARDING_THREE.QUESTIONS.${businessType}`) }}
        </p>
        <p
          class="m-0 max-w-[90%] self-start rounded-lg bg-n-solid-1 px-2.5 py-2 dark:bg-n-solid-3"
          data-testid="preview-sample"
        >
          {{ sample }}
        </p>
      </template>
      <p
        v-for="(message, index) in messages"
        :key="index"
        class="m-0 max-w-[90%] whitespace-pre-wrap break-words rounded-lg px-2.5 py-2"
        :class="
          message.role === 'user'
            ? 'self-end bg-n-teal-3 text-n-teal-12'
            : 'self-start bg-n-solid-1 dark:bg-n-solid-3'
        "
        :data-message-role="message.role"
      >
        {{ message.content }}
      </p>
      <p
        v-if="sending"
        class="m-0 text-xs text-crm-menu-text dark:text-crm-menu-text-dark"
        role="status"
      >
        {{ t('ONBOARDING_ASSISTANT.THINKING') }}
      </p>
    </div>
    <div v-if="live" class="space-y-2 p-3">
      <p
        v-if="!blocked"
        class="m-0 text-xs text-crm-menu-text dark:text-crm-menu-text-dark"
      >
        {{ t('ONBOARDING_THREE.REAL_TEST') }}
      </p>
      <p
        v-if="!blocked && testsLeft > 0"
        class="m-0 text-xs text-crm-menu-text dark:text-crm-menu-text-dark"
        role="status"
      >
        {{ t('ONBOARDING_THREE.TESTS_LEFT', { count: testsLeft }, testsLeft) }}
      </p>
      <p
        v-if="blocked"
        class="m-0 text-xs text-crm-menu-text dark:text-crm-menu-text-dark"
        role="status"
      >
        {{ unavailable || t('ONBOARDING_THREE.TEST_PAUSED.quota_exhausted') }}
      </p>
      <form
        v-if="!blocked"
        class="flex items-start gap-2"
        @submit.prevent="send"
      >
        <Input
          v-model="question"
          class="min-w-0 flex-1"
          :maxlength="PLAYGROUND_MESSAGE_LIMIT"
          :disabled="sending || loading"
          :aria-label="t('ONBOARDING_THREE.QUESTION')"
          :placeholder="t('ONBOARDING_THREE.QUESTION')"
        />
        <Button
          size="sm"
          intent="primary"
          type="submit"
          class="shrink-0"
          :is-loading="sending"
          :disabled="sending || loading || !question.trim()"
        >
          {{ t('ONBOARDING_THREE.SEND') }}
        </Button>
      </form>
    </div>
  </section>
</template>
