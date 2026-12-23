<script setup>
import { computed, ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import Button from 'dashboard/components-next/button/Button.vue';
const props = defineProps({
  entries: { type: Array, default: () => [] },
  source: { type: String, required: true },
});
const { t, locale } = useI18n();
const HISTORY_PREVIEW_COUNT = 5;
const expanded = ref(false);
watch(
  () => props.entries,
  () => {
    expanded.value = false;
  }
);
const visibleEntries = computed(() =>
  expanded.value ? props.entries : props.entries.slice(0, HISTORY_PREVIEW_COUNT)
);
const reasonKeys = {
  created: 'created',
  manual: 'moved_user',
  drag: 'moved_user',
  won: 'won',
  lost: 'lost',
  reopened: 'reopened',
  first_reply: 'first_reply',
  appointment: 'appointment',
  automation: 'automation',
  stage_deleted: 'stage_deleted',
  contact_merged: 'contact_merged',
};
const label = entry =>
  t(`SALES_PIPELINE.PANEL.HISTORY_REASONS.${reasonKeys[entry.reason]}`, {
    user:
      entry.actorName || t(`SALES_PIPELINE.PANEL.ACTORS.${entry.actorType}`),
    to: entry.toStageName,
    source: t(`SALES_PIPELINE.SOURCES.${props.source}`),
  });
const dateLabel = seconds =>
  new Intl.DateTimeFormat(locale.value, {
    dateStyle: 'medium',
    timeStyle: 'short',
  }).format(new Date(seconds * 1000));
</script>

<template>
  <div class="flex flex-col gap-2 border-t border-n-weak pt-3">
    <h3 class="m-0 text-xs font-medium text-n-slate-11">
      {{ $t('SALES_PIPELINE.HISTORY') }}
    </h3>
    <ol class="m-0 flex list-none flex-col gap-0 p-0">
      <li
        v-for="entry in visibleEntries"
        :key="entry.id"
        class="relative border-s border-n-weak ps-4 pb-3 break-words before:absolute before:-start-1 before:top-1.5 before:size-2 before:rounded-full before:bg-n-slate-8"
      >
        <p class="m-0">
          {{ label(entry) }}
        </p>
        <time
          :datetime="new Date(entry.createdAt * 1000).toISOString()"
          class="text-xs text-n-slate-11"
        >
          {{ dateLabel(entry.createdAt) }}
        </time>
      </li>
    </ol>
    <Button
      v-if="!expanded && entries.length > HISTORY_PREVIEW_COUNT"
      intent="link"
      :label="$t('SALES_PIPELINE.PANEL.SEE_ALL')"
      @click="expanded = true"
    />
  </div>
</template>
