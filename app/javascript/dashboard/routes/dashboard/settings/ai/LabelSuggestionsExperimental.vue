<script setup>
import { computed, onMounted, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import { useRouter } from 'vue-router';
import { useAccount } from 'dashboard/composables/useAccount';
import { useAlert } from 'dashboard/composables';
import labelSuggestionsAPI from 'dashboard/api/captain/labelSuggestions';
import Button from 'dashboard/components-next/button/Button.vue';
import Label from 'dashboard/components-next/label/Label.vue';
import LabelSuggestionsDialog from './LabelSuggestionsDialog.vue';
import {
  MODE,
  barPercent,
  hasHiddenLabels,
  visibleLabels,
} from './labelSuggestions';

const { t } = useI18n();
const router = useRouter();
const { updateAccount, accountScopedRoute } = useAccount();

const panel = ref(null);
const loading = ref(true);
const failed = ref(false);
const saving = ref(false);
const showAll = ref(false);
const dialog = ref(null);

const isActive = computed(() => panel.value?.status === 'active');
const fewLabels = computed(() => panel.value?.reason === 'few_labels');
const labels = computed(() =>
  visibleLabels(panel.value?.labels, showAll.value)
);
const canSeeAll = computed(() => hasHiddenLabels(panel.value?.labels));
const tenths = computed(() => panel.value?.overall_tenths ?? null);
const description = computed(() => {
  const mode = panel.value?.mode;
  if (mode === MODE.READY) return t('LABEL_SUGGESTIONS.DESC_READY');
  if (mode === MODE.ALL) return t('LABEL_SUGGESTIONS.DESC_ALL');
  return t('LABEL_SUGGESTIONS.DESC_OFF');
});

const load = async () => {
  loading.value = true;
  failed.value = false;
  try {
    const { data } = await labelSuggestionsAPI.getPanel();
    panel.value = data;
  } catch {
    failed.value = true;
  } finally {
    loading.value = false;
  }
};

const save = async mode => {
  if (saving.value) return;
  saving.value = true;
  try {
    await updateAccount({ label_suggestion_mode: mode });
    await load();
    dialog.value?.close();
    useAlert(
      mode === MODE.OFF
        ? t('LABEL_SUGGESTIONS.ALERTS.OFF')
        : t('LABEL_SUGGESTIONS.ALERTS.ON')
    );
  } catch {
    useAlert(t('LABEL_SUGGESTIONS.ALERTS.ERROR'));
  } finally {
    saving.value = false;
  }
};

const labelsRoute = () => router.push(accountScopedRoute('labels_list'));
const rowAccuracy = row => {
  if (row.status === 'few_examples') return t('LABEL_SUGGESTIONS.FEW_EXAMPLES');
  if (row.tenths === null) return t('LABEL_SUGGESTIONS.NOT_MEASURED');
  return t('LABEL_SUGGESTIONS.OF_TEN', { count: row.tenths });
};

onMounted(load);
</script>

<template>
  <section
    v-if="loading || failed || panel?.available"
    class="flex flex-col gap-3"
    aria-labelledby="support-experimental"
    data-testid="label-suggestions"
  >
    <div>
      <h2 id="support-experimental" class="m-0 text-heading-2 text-n-slate-12">
        {{ t('LABEL_SUGGESTIONS.SECTION_TITLE') }}
      </h2>
      <p class="m-0 text-[13px] leading-[18px] text-n-slate-11">
        {{ t('LABEL_SUGGESTIONS.SECTION_DESC') }}
      </p>
    </div>

    <div
      v-if="loading"
      class="h-28 animate-pulse rounded-xl bg-n-slate-3"
      :aria-label="t('SUPPORT_TASKS.LOADING')"
      data-testid="label-suggestions-loading"
    />
    <div
      v-else-if="failed"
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
      v-else
      class="overflow-hidden rounded-xl border border-solid border-n-weak bg-n-solid-2"
    >
      <div class="flex flex-wrap items-start justify-between gap-3 px-5 py-4">
        <div class="min-w-0">
          <div class="flex flex-wrap items-center gap-2">
            <h3 class="m-0 text-heading-3 text-n-slate-12">
              {{ t('LABEL_SUGGESTIONS.NAME') }}
            </h3>
            <Label
              compact
              :color="isActive ? 'teal' : 'slate'"
              :label="
                isActive
                  ? t('LABEL_SUGGESTIONS.BADGE_ACTIVE')
                  : t('LABEL_SUGGESTIONS.BADGE_STUDYING')
              "
              data-testid="label-suggestions-badge"
            />
          </div>
          <p class="m-0 mt-1 text-body-main text-n-slate-11">
            {{ description }}
          </p>
          <p
            v-if="fewLabels"
            class="m-0 mt-2 text-body-main text-n-slate-11"
            data-testid="label-suggestions-few-labels"
          >
            {{ t('LABEL_SUGGESTIONS.FEW_LABELS') }}
            <button
              type="button"
              class="cursor-pointer border-0 bg-transparent p-0 text-body-main text-n-blue-11 hover:underline"
              @click="labelsRoute"
            >
              {{ t('LABEL_SUGGESTIONS.CREATE_LABELS') }}
            </button>
          </p>
        </div>
        <div v-if="!fewLabels || isActive" class="flex items-center gap-2">
          <Button
            v-if="isActive"
            sm
            intent="secondary"
            :disabled="saving"
            :label="t('LABEL_SUGGESTIONS.TURN_OFF')"
            data-testid="label-suggestions-off"
            @click="save(MODE.OFF)"
          />
          <Button
            sm
            intent="secondary"
            :label="
              isActive
                ? t('LABEL_SUGGESTIONS.CHANGE')
                : t('LABEL_SUGGESTIONS.ACTIVATE')
            "
            data-testid="label-suggestions-activate"
            @click="dialog.open()"
          />
        </div>
      </div>

      <div class="px-5 pb-4">
        <div class="flex flex-wrap items-baseline justify-between gap-x-4">
          <p
            class="m-0 text-body-main text-n-slate-12"
            data-testid="label-suggestions-accuracy"
          >
            <template v-if="tenths === null">
              {{ t('LABEL_SUGGESTIONS.ACCURACY_NONE') }}
            </template>
            <template v-else>
              {{ t('LABEL_SUGGESTIONS.ACCURACY', { count: tenths }) }}
            </template>
          </p>
          <p class="m-0 text-body-main text-n-slate-11">
            {{
              t(
                'LABEL_SUGGESTIONS.LEARNED',
                { count: panel.learned_conversations },
                panel.learned_conversations
              )
            }}
          </p>
        </div>
        <div
          class="relative mt-2 h-1.5 rounded-full bg-n-slate-4"
          role="progressbar"
          aria-valuemin="0"
          aria-valuemax="10"
          :aria-valuenow="tenths ?? undefined"
          :aria-valuetext="
            tenths === null
              ? t('LABEL_SUGGESTIONS.ACCURACY_NONE')
              : t('LABEL_SUGGESTIONS.ACCURACY', { count: tenths })
          "
        >
          <div
            class="h-full rounded-full bg-n-blue-9"
            :style="{ width: `${barPercent(tenths)}%` }"
          />
          <span
            class="absolute -top-1 h-3.5 w-0.5 -translate-x-1/2 rounded bg-n-slate-12"
            :style="{ left: `${barPercent(panel.goal_tenths)}%` }"
            aria-hidden="true"
          />
        </div>
        <p
          class="m-0 mt-1.5 text-[12px] leading-4 text-n-slate-11"
          :style="{
            paddingLeft: `calc(${barPercent(panel.goal_tenths)}% - 24px)`,
          }"
        >
          {{ t('LABEL_SUGGESTIONS.GOAL', { count: panel.goal_tenths }) }}
        </p>
      </div>

      <ul
        v-if="labels.length"
        class="m-0 list-none border-0 border-t border-solid border-n-weak p-0"
        data-testid="label-suggestions-list"
      >
        <li
          v-for="row in labels"
          :key="row.label_id"
          class="grid grid-cols-[minmax(0,1fr)_auto_5.5rem] items-center gap-x-4 border-0 border-b border-solid border-n-weak px-5 py-2.5 last:border-b-0"
          data-testid="label-suggestions-row"
        >
          <span class="flex min-w-0 items-center gap-2 text-sm text-n-slate-12">
            <span
              class="size-2 shrink-0 rounded-full"
              :style="{ backgroundColor: row.color }"
              aria-hidden="true"
            />
            <span class="truncate">{{ row.title }}</span>
          </span>
          <span class="text-sm tabular-nums text-n-slate-11">
            {{ rowAccuracy(row) }}
          </span>
          <span
            class="text-right text-sm"
            :class="
              row.status === 'ready' ? 'text-n-teal-11' : 'text-n-slate-11'
            "
          >
            {{
              row.status === 'ready'
                ? t('LABEL_SUGGESTIONS.STATUS_READY')
                : t('LABEL_SUGGESTIONS.STATUS_STUDYING')
            }}
          </span>
        </li>
      </ul>
      <div
        v-if="canSeeAll"
        class="border-0 border-t border-solid border-n-weak px-5 py-2"
      >
        <Button
          sm
          intent="tertiary"
          :label="
            showAll
              ? t('LABEL_SUGGESTIONS.SEE_LESS')
              : t('LABEL_SUGGESTIONS.SEE_ALL', { count: panel.labels.length })
          "
          data-testid="label-suggestions-see-all"
          @click="showAll = !showAll"
        />
      </div>
    </div>

    <LabelSuggestionsDialog
      v-if="panel?.available"
      ref="dialog"
      :panel="panel"
      :saving="saving"
      @confirm="save"
    />
  </section>
</template>
