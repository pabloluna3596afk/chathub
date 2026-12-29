<script setup>
import { computed, ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { useCalendarTime } from 'dashboard/composables/useCalendarTime';
import Button from 'dashboard/components-next/button/Button.vue';
import ActivitySection from 'dashboard/components-next/ActivitySection.vue';
import ActivityChange from 'dashboard/components-next/ActivityChange.vue';
const props = defineProps({
  entries: { type: Array, default: () => [] },
  source: { type: String, required: true },
});
const { formatEventWhen } = useCalendarTime();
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
  formatEventWhen(new Date(seconds * 1000).toISOString(), locale.value);
</script>

<template>
  <ActivitySection
    :label="$t('INTERNAL_TASKS.EDITOR.ACTIVITY')"
    :count="entries.length"
  >
    <p v-if="!entries.length" class="m-0 text-n-slate-11">
      {{ $t('SALES_PIPELINE.PANEL.NO_HISTORY') }}
    </p>
    <ol v-else class="m-0 flex list-none flex-col gap-3 p-0">
      <li v-for="entry in visibleEntries" :key="entry.id" class="break-words">
        <p class="m-0">
          {{ label(entry) }}
        </p>
        <ActivityChange
          v-if="entry.fromStageName && entry.toStageName"
          :from="entry.fromStageName"
          :to="entry.toStageName"
        />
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
      intent="tertiary"
      class="self-start"
      :label="$t('SALES_PIPELINE.PANEL.SEE_ALL')"
      @click="expanded = true"
    />
  </ActivitySection>
</template>
