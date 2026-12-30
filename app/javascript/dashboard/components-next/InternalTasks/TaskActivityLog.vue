<script setup>
import { computed, ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { useStore, useMapGetter } from 'dashboard/composables/store';
import { useAlert } from 'dashboard/composables';
import { dynamicTime } from 'shared/helpers/timeHelper';
import { escapeHtml } from 'shared/helpers/HTMLSanitizer';
import { highlightActivityNames } from 'dashboard/helper/activityMessageHighlighter';
import Input from 'next/input/Input.vue';
import Button from 'next/button/Button.vue';

const props = defineProps({
  events: { type: Array, default: () => [] },
  taskId: { type: [String, Number], required: true },
  conversationId: { type: [String, Number], default: null },
});
const { t, locale } = useI18n();
const store = useStore();
const uiFlags = useMapGetter('internalTasks/getUIFlags');
const timezone = useMapGetter('internalTasks/getTimezone');
const body = ref('');
const ACTIVITY_PREVIEW_COUNT = 5;
const showAll = ref(false);
const expanded = ref(false);
watch(
  () => props.taskId,
  () => {
    showAll.value = false;
    expanded.value = false;
  }
);
const sorted = computed(() => [...props.events].sort((a, b) => b.id - a.id));
const notes = computed(() =>
  sorted.value.filter(event => event.eventType === 'comment')
);
const activity = computed(() =>
  sorted.value.filter(event => event.eventType !== 'comment')
);
const visibleActivity = computed(() =>
  showAll.value
    ? activity.value
    : activity.value.slice(0, ACTIVITY_PREVIEW_COUNT)
);
const valueLabel = (field, value) => {
  if (value === null || value === undefined || value === '')
    return t('INTERNAL_TASKS.ASSIGNER.NONE');
  if (field === 'priority')
    return t(`INTERNAL_TASKS.PRIORITY.${value.toUpperCase()}`);
  if (field === 'status')
    return t(`INTERNAL_TASKS.STATUS.${value.toUpperCase()}`);
  if (field === 'dueAt') {
    const dueAt = typeof value === 'number' ? value : Date.parse(value) / 1000;
    return new Intl.DateTimeFormat(locale.value, {
      timeZone: timezone.value,
      day: 'numeric',
      month: 'short',
      year: 'numeric',
      hour: '2-digit',
      minute: '2-digit',
      hour12: false,
    }).format(new Date(dueAt * 1000));
  }
  return value;
};
const changes = event => {
  const metadata = event.metadata || {};
  if (event.eventType === 'details_updated') {
    const fields = {
      title: 'FORM.TITLE',
      description: 'EDITOR.DESCRIPTION',
      priority: 'EDITOR.PRIORITY',
      dueAt: 'EDITOR.DUE',
      blockedReason: 'EDITOR.BLOCKED_REASON',
    };
    return Object.entries(metadata.changes || {})
      .filter(
        ([field, values]) =>
          fields[field] && Array.isArray(values) && values.length === 2
      )
      .map(([field, values]) => ({
        field: t(`INTERNAL_TASKS.${fields[field]}`),
        from: valueLabel(field, values[0]),
        to: valueLabel(field, values[1]),
      }));
  }
  if (
    ['status_changed', 'completed', 'cancelled'].includes(event.eventType) &&
    'from' in metadata &&
    'to' in metadata
  )
    return [
      {
        field: t('INTERNAL_TASKS.EDITOR.STATE'),
        from: valueLabel('status', metadata.from),
        to: valueLabel('status', metadata.to),
      },
    ];
  if (
    ['assigned', 'team_changed'].includes(event.eventType) &&
    'fromName' in metadata &&
    'toName' in metadata
  )
    return [
      {
        field: t(
          event.eventType === 'assigned'
            ? 'INTERNAL_TASKS.EDITOR.ASSIGNEE'
            : 'INTERNAL_TASKS.LIST.TEAM'
        ),
        from: valueLabel('', metadata.fromName),
        to: valueLabel('', metadata.toName),
      },
    ];
  return [];
};
const label = event => {
  const actor = event.user?.name;
  const name = actor
    ? highlightActivityNames(escapeHtml(actor), [actor])
    : t('INTERNAL_TASKS.ACTIVITY.SYSTEM');
  const key = `INTERNAL_TASKS.ACTIVITY.SENTENCES.${event.eventType.toUpperCase()}`;
  const eventChanges = changes(event).map(change => ({
    field: escapeHtml(change.field),
    from: escapeHtml(String(change.from)),
    to: escapeHtml(String(change.to)),
  }));
  if (event.eventType === 'assigned') {
    eventChanges.forEach(change => {
      change.from = highlightActivityNames(change.from, [
        event.metadata?.fromName,
      ]);
      change.to = highlightActivityNames(change.to, [event.metadata?.toName]);
    });
  }
  if (
    ['status_changed', 'completed', 'cancelled'].includes(event.eventType) &&
    eventChanges.length
  )
    return t('INTERNAL_TASKS.ACTIVITY.SENTENCES.STATUS_TRANSITION', {
      name,
      ...eventChanges[0],
    });
  const sentence = t(key, {
    name,
    status:
      ['status_changed', 'completed', 'cancelled'].includes(event.eventType) &&
      event.metadata?.to
        ? t(`INTERNAL_TASKS.STATUS.${event.metadata.to.toUpperCase()}`)
        : '',
  });
  if (!eventChanges.length) return sentence;
  const detail = eventChanges
    .map(change =>
      event.eventType === 'details_updated'
        ? t('INTERNAL_TASKS.ACTIVITY.CHANGE', change)
        : `${change.from} → ${change.to}`
    )
    .join(' · ');
  return `${sentence}: ${detail}`;
};
const submitNote = async () => {
  if (!body.value.trim() || uiFlags.value.isUpdating) return;
  try {
    await store.dispatch('internalTasks/addTaskComment', {
      taskId: props.taskId,
      conversationId: props.conversationId,
      comment: body.value.trim(),
    });
    body.value = '';
  } catch {
    useAlert(t('INTERNAL_TASKS.ERRORS.SAVE'));
  }
};
</script>

<template>
  <div class="flex flex-col gap-3.5">
    <section class="flex flex-col gap-1.5">
      <h3 class="m-0 text-sm font-medium text-n-slate-12">
        {{ t('INTERNAL_TASKS.EDITOR.NOTES') }}
      </h3>
      <div v-for="note in notes" :key="note.id" class="text-ctl">
        <p class="m-0 text-n-slate-12">
          <span :class="{ 'font-semibold': note.user?.name }">{{
            note.user?.name || t('INTERNAL_TASKS.ACTIVITY.SYSTEM')
          }}</span>
          <span class="text-n-slate-11">
            {{ `· ${dynamicTime(note.createdAt)}` }}
          </span>
        </p>
        <p class="m-0 whitespace-pre-wrap break-words text-n-slate-11">
          {{ note.metadata.comment }}
        </p>
      </div>
      <div class="flex items-center gap-1">
        <div class="min-w-0 flex-1">
          <Input
            v-model="body"
            :aria-label="t('INTERNAL_TASKS.EDITOR.NOTES')"
            :placeholder="t('INTERNAL_TASKS.EDITOR.NOTE_PLACEHOLDER')"
            @enter="submitNote"
          />
        </div>
        <Button
          v-if="body.trim()"
          type="button"
          intent="tertiary"
          icon="i-lucide-arrow-up"
          :aria-label="t('INTERNAL_TASKS.NOTES.ADD')"
          :disabled="uiFlags.isUpdating"
          @click="submitNote"
        />
      </div>
    </section>
    <section class="flex flex-col gap-2">
      <button
        type="button"
        class="flex items-center gap-2 rounded-md p-0 text-start text-sm font-medium text-n-slate-12 focus-visible:outline focus-visible:outline-2 focus-visible:outline-n-brand"
        :aria-expanded="expanded"
        @click="expanded = !expanded"
      >
        <span
          class="size-3"
          :class="expanded ? 'i-lucide-chevron-down' : 'i-lucide-chevron-right'"
          aria-hidden="true"
        />
        {{ t('INTERNAL_TASKS.EDITOR.ACTIVITY') }}
        <span class="rounded bg-n-alpha-1 px-1 text-xs tabular-nums">{{
          activity.length
        }}</span>
      </button>
      <template v-if="expanded">
        <div
          v-for="event in visibleActivity"
          :key="event.id"
          class="text-ctl text-n-slate-11"
        >
          <p class="m-0 whitespace-pre-wrap break-words">
            <span v-dompurify-html="label(event)" /> ·
            {{ dynamicTime(event.createdAt) }}
          </p>
        </div>
        <Button
          v-if="!showAll && activity.length > ACTIVITY_PREVIEW_COUNT"
          type="button"
          intent="link"
          class="w-fit"
          :label="t('INTERNAL_TASKS.EDITOR.VIEW_ALL')"
          @click="showAll = true"
        />
      </template>
    </section>
  </div>
</template>
