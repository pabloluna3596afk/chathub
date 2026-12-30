<script setup>
import { computed, ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { useStore, useMapGetter } from 'dashboard/composables/store';
import { useAlert } from 'dashboard/composables';
import { dynamicTime } from 'shared/helpers/timeHelper';
import Input from 'next/input/Input.vue';
import Button from 'next/button/Button.vue';
import ActivitySection from 'dashboard/components-next/ActivitySection.vue';
import ActivityChange from 'dashboard/components-next/ActivityChange.vue';

const props = defineProps({
  events: { type: Array, default: () => [] },
  taskId: { type: [String, Number], required: true },
  conversationId: { type: [String, Number], default: null },
});
const { t } = useI18n();
const store = useStore();
const uiFlags = useMapGetter('internalTasks/getUIFlags');
const body = ref('');
const ACTIVITY_PREVIEW_COUNT = 5;
const showAll = ref(false);
watch(
  () => props.taskId,
  () => {
    showAll.value = false;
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
const label = event => {
  const key = `INTERNAL_TASKS.ACTIVITY.SENTENCES.${event.eventType.toUpperCase()}`;
  const name = event.user?.name || t('INTERNAL_TASKS.ACTIVITY.SYSTEM');
  return t(key, {
    name,
    status:
      ['status_changed', 'completed', 'cancelled'].includes(event.eventType) &&
      event.metadata?.to
        ? t(`INTERNAL_TASKS.STATUS.${event.metadata.to.toUpperCase()}`)
        : '',
  });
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
          {{ note.user?.name || t('INTERNAL_TASKS.ACTIVITY.SYSTEM') }}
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
    <ActivitySection
      :key="taskId"
      :label="t('INTERNAL_TASKS.EDITOR.ACTIVITY')"
      :count="activity.length"
    >
      <div
        v-for="event in visibleActivity"
        :key="event.id"
        class="m-0 text-ctl text-n-slate-11"
      >
        <p class="m-0">
          {{ label(event) }} · {{ dynamicTime(event.createdAt) }}
        </p>
        <ActivityChange
          v-if="
            ['status_changed', 'completed', 'cancelled'].includes(
              event.eventType
            ) &&
            event.metadata?.from &&
            event.metadata?.to
          "
          :from="
            t(`INTERNAL_TASKS.STATUS.${event.metadata.from.toUpperCase()}`)
          "
          :to="t(`INTERNAL_TASKS.STATUS.${event.metadata.to.toUpperCase()}`)"
        />
      </div>
      <Button
        v-if="!showAll && activity.length > ACTIVITY_PREVIEW_COUNT"
        type="button"
        intent="link"
        class="w-fit"
        :label="t('INTERNAL_TASKS.EDITOR.VIEW_ALL')"
        @click="showAll = true"
      />
    </ActivitySection>
  </div>
</template>
