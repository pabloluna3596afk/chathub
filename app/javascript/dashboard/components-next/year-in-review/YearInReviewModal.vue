<script setup>
import { computed, nextTick, ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { formatDuration } from 'shared/helpers/timeHelper';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import ShareModal from './ShareModal.vue';
import { REVIEW_YEAR, useYearInReview } from './useYearInReview';

const emit = defineEmits(['close']);
const { t, locale } = useI18n();
const { review, isAvailable } = useYearInReview();
const dialog = ref(null);
const summary = ref(null);
const showShareModal = ref(false);
const number = value =>
  value == null
    ? t('YEAR_IN_REVIEW.SUMMARY.UNAVAILABLE')
    : new Intl.NumberFormat(locale.value).format(value);
const date = value =>
  new Intl.DateTimeFormat(locale.value, {
    day: 'numeric',
    month: 'long',
    timeZone: 'UTC',
  }).format(new Date(`${value}T00:00:00Z`));
const metrics = computed(() => {
  const data = review.value;
  if (!data) return [];
  return [
    ['CONVERSATIONS', number(data.total_conversations)],
    ['REPLIES', number(data.replies_sent)],
    ['NOTES', number(data.private_notes_sent)],
    ['RESOLVED', number(data.resolved_conversations)],
    [
      'BUSIEST_DAY',
      data.busiest_day
        ? t(
            'YEAR_IN_REVIEW.SUMMARY.DAY_VALUE',
            {
              date: date(data.busiest_day.date),
              count: number(data.busiest_day.count),
            },
            data.busiest_day.count
          )
        : t('YEAR_IN_REVIEW.SUMMARY.UNAVAILABLE'),
    ],
    [
      'BUSIEST_HOUR',
      data.busiest_hour == null
        ? t('YEAR_IN_REVIEW.SUMMARY.UNAVAILABLE')
        : `${String(data.busiest_hour).padStart(2, '0')}:00 UTC`,
    ],
    [
      'RESPONSE_TIME',
      data.avg_first_response_seconds == null
        ? t('YEAR_IN_REVIEW.SUMMARY.UNAVAILABLE')
        : formatDuration(data.avg_first_response_seconds),
    ],
    [
      'CSAT',
      data.csat
        ? t(
            'YEAR_IN_REVIEW.SUMMARY.CSAT_VALUE',
            {
              rating: number(data.csat.average_rating),
              count: number(data.csat.total),
            },
            data.csat.total
          )
        : t('YEAR_IN_REVIEW.SUMMARY.UNAVAILABLE'),
    ],
    ['FIVE_STARS', number(data.csat?.five_star_count)],
  ].map(([key, value]) => ({
    key,
    value,
    label: t(`YEAR_IN_REVIEW.SUMMARY.${key}`),
  }));
});

const open = async () => {
  if (!isAvailable.value) return;
  await nextTick();
  dialog.value?.open();
};
const close = () => dialog.value?.close();
watch(review, () => {
  showShareModal.value = false;
  close();
});
defineExpose({ open, close });
</script>

<template>
  <Dialog
    ref="dialog"
    width="2xl"
    body-scroll
    :title="t('YEAR_IN_REVIEW.SUMMARY.TITLE', { year: REVIEW_YEAR })"
    :description="t('YEAR_IN_REVIEW.SUMMARY.DESCRIPTION')"
    @close="emit('close')"
  >
    <div ref="summary" class="bg-n-solid-1 text-n-slate-12 p-4 rounded-lg">
      <h4 class="mt-0 mb-4 text-base font-medium">
        {{ t('YEAR_IN_REVIEW.SUMMARY.TITLE', { year: REVIEW_YEAR }) }}
      </h4>
      <dl class="m-0 grid grid-cols-1 sm:grid-cols-2 gap-x-6 gap-y-5">
        <div v-for="metric in metrics" :key="metric.key" class="min-w-0">
          <dt class="text-xs text-n-slate-11">{{ metric.label }}</dt>
          <dd class="m-0 mt-1 text-base font-medium break-words">
            {{ metric.value }}
          </dd>
        </div>
      </dl>
      <p class="mb-0 mt-5 text-xs text-n-slate-11">
        {{ t('YEAR_IN_REVIEW.SUMMARY.PERIOD') }}
      </p>
    </div>
    <template #footer>
      <div class="flex gap-3 justify-end">
        <Button
          type="button"
          intent="secondary"
          :label="t('YEAR_IN_REVIEW.CLOSE')"
          @click="close"
        />
        <Button
          type="button"
          intent="primary"
          icon="i-lucide-download"
          :label="t('YEAR_IN_REVIEW.SUMMARY.SAVE_IMAGE')"
          @click="showShareModal = true"
        />
      </div>
    </template>
  </Dialog>
  <ShareModal
    :show="showShareModal"
    :slide-element="summary"
    :year="REVIEW_YEAR"
    @close="showShareModal = false"
  />
</template>
