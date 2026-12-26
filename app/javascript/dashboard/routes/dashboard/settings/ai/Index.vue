<script setup>
import { computed, ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { useMapGetter } from 'dashboard/composables/store';
import { useAccount } from 'dashboard/composables/useAccount';
import { useCaptain } from 'dashboard/composables/useCaptain';
import { FEATURE_FLAGS } from 'dashboard/featureFlags';
import AiUsageAPI from 'dashboard/api/aiUsage';
import usageBreakdownApi from 'dashboard/api/captain/usageBreakdown';
import Button from 'dashboard/components-next/button/Button.vue';
import SupportTasksUsage from './SupportTasksUsage.vue';
import SupportTaskRow from './SupportTaskRow.vue';
import SupportTemplateCap from './SupportTemplateCap.vue';
import LabelSuggestionsExperimental from './LabelSuggestionsExperimental.vue';
import { CONTROL, groupSupportTasks } from './supportTasks';

const { t } = useI18n();
const accountId = useMapGetter('getCurrentAccountId');
const isFeatureEnabledonAccount = useMapGetter(
  'accounts/isFeatureEnabledonAccount'
);
const { currentAccount } = useAccount();
const { internalLimits, usagePeriodEnd, fetchLimits } = useCaptain();

const canManage = computed(() =>
  isFeatureEnabledonAccount.value(accountId.value, FEATURE_FLAGS.CAPTAIN)
);
const loading = ref(true);
const failed = ref(false);
const rows = ref([]);
const bagMode = ref('included');
const periodEnd = ref('');

const groups = computed(() => groupSupportTasks(rows.value));
const sections = computed(() =>
  [
    ['auto', groups.value.auto, 'AUTO'],
    ['onRequest', groups.value.onRequest, 'REQUEST'],
    ['other', groups.value.other, 'OTHER'],
  ].filter(([, list]) => list.length)
);
const spentTotal = computed(() =>
  rows.value.reduce((sum, row) => sum + (Number(row.units) || 0), 0)
);
const hasRows = computed(() => sections.value.length > 0);

// What the audio row says follows the choice, so it never claims a button when audios open by themselves.
// The same price covers the audios Captain transcribes in the chats it answers, so it is named when the
// account has an assistant in an inbox.
const audioDescription = task => {
  const mode =
    currentAccount.value?.settings?.audio_transcription_mode || 'button';
  if (mode === 'off') return t('SUPPORT_TASKS.AUDIO_OFF');
  const base =
    mode === 'automatic'
      ? t('SUPPORT_TASKS.AUDIO_AUTOMATIC')
      : t('SUPPORT_TASKS.AUDIO_BUTTON');
  return task.captain ? base + t('SUPPORT_TASKS.AUDIO_CAPTAIN') : base;
};
const describe = task =>
  task.control === CONTROL.AUDIO_MODE ? audioDescription(task) : '';

let loadToken = 0;
const load = async () => {
  loadToken += 1;
  const token = loadToken;
  loading.value = true;
  failed.value = false;
  try {
    fetchLimits();
    const [breakdown, usage] = await Promise.all([
      usageBreakdownApi.getUsageBreakdown({
        bucket: 'internal',
        include_idle: true,
      }),
      AiUsageAPI.get(),
    ]);
    if (token !== loadToken) return;
    rows.value = breakdown.data.buckets?.internal || [];
    bagMode.value = usage.data.bag_modes?.internal || 'included';
    periodEnd.value = usage.data.period_end || '';
  } catch {
    if (token === loadToken) failed.value = true;
  } finally {
    if (token === loadToken) loading.value = false;
  }
};

// The account arrives after the page when it is opened directly or reloaded, so wait for it.
// Load once per account; a different account loads again.
let loadedFor = null;
watch(
  [canManage, accountId],
  ([enabled, id]) => {
    if (!enabled || loadedFor === id) return;
    loadedFor = id;
    load();
  },
  { immediate: true }
);
</script>

<template>
  <div class="flex w-full max-w-4xl flex-col gap-6 ltr:mr-auto">
    <header>
      <h1 class="m-0 min-w-0 break-words text-heading-1 text-n-slate-12">
        {{ t('SIDEBAR_AI.SUPPORT_TASKS') }}
      </h1>
      <p class="mb-0 mt-2 text-body-main text-n-slate-11">
        {{ t('SUPPORT_TASKS.INTRO') }}
      </p>
    </header>

    <template v-if="canManage">
      <SupportTasksUsage
        :limits="internalLimits"
        :mode="bagMode"
        :period-end="periodEnd || usagePeriodEnd || ''"
        :loading="loading"
        :spent-total="spentTotal"
      />

      <div
        v-if="failed"
        class="flex flex-wrap items-center justify-between gap-3 rounded-xl border border-solid border-n-weak bg-n-solid-2 px-5 py-4"
      >
        <p class="m-0 text-body-main text-n-ruby-11" role="alert">
          {{ t('SUPPORT_TASKS.ERROR') }}
        </p>
        <Button
          sm
          intent="secondary"
          :label="t('SUPPORT_TASKS.RETRY')"
          @click="load"
        />
      </div>

      <div
        v-else-if="loading"
        class="flex flex-col gap-3"
        :aria-label="t('SUPPORT_TASKS.LOADING')"
        data-testid="support-loading"
      >
        <div
          v-for="index in 3"
          :key="index"
          class="h-16 animate-pulse rounded-xl bg-n-slate-3"
        />
      </div>

      <template v-else>
        <p
          v-if="!hasRows"
          class="m-0 text-body-main text-n-slate-11"
          role="status"
        >
          {{ t('SUPPORT_TASKS.EMPTY') }}
        </p>
        <section
          v-for="[key, list, title] in sections"
          :key="key"
          class="flex flex-col gap-3"
          :aria-labelledby="`support-${key}`"
        >
          <div>
            <h2
              :id="`support-${key}`"
              class="m-0 text-heading-2 text-n-slate-12"
            >
              {{ t(`SUPPORT_TASKS.${title}_TITLE`) }}
            </h2>
            <p class="m-0 text-[13px] leading-[18px] text-n-slate-11">
              {{ t(`SUPPORT_TASKS.${title}_DESC`) }}
            </p>
          </div>
          <ul
            class="m-0 flex list-none flex-col overflow-hidden rounded-xl border border-solid border-n-weak bg-n-solid-2 p-0"
          >
            <SupportTaskRow
              v-for="task in list"
              :key="task.feature"
              :task="task"
              :description="describe(task)"
            />
          </ul>
        </section>
      </template>

      <LabelSuggestionsExperimental />

      <section class="flex flex-col gap-3" aria-labelledby="support-cap">
        <div>
          <h2 id="support-cap" class="m-0 text-heading-2 text-n-slate-12">
            {{ t('SUPPORT_TASKS.CAP_TITLE') }}
          </h2>
          <p class="m-0 text-[13px] leading-[18px] text-n-slate-11">
            {{ t('SUPPORT_TASKS.CAP_DESC') }}
          </p>
        </div>
        <ul
          class="m-0 list-none overflow-hidden rounded-xl border border-solid border-n-weak bg-n-solid-2 p-0"
        >
          <SupportTemplateCap />
        </ul>
      </section>
    </template>
  </div>
</template>
