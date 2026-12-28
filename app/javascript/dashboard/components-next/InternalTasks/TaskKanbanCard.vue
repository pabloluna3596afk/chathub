<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import { useRoute, useRouter } from 'vue-router';
import { frontendURL, taskUrl } from 'dashboard/helper/URLHelper';
import { useMapGetter } from 'dashboard/composables/store';
import { taskDueLabel, taskIsOverdue } from 'dashboard/helper/taskDates';
import { CHAT_ACTION_TOOLTIP_CLASS } from 'dashboard/helper/chatActionTooltip';
import Avatar from 'next/avatar/Avatar.vue';

const props = defineProps({
  task: { type: Object, required: true },
  isActive: { type: Boolean, default: false },
});

const { t, locale } = useI18n();
const timezone = useMapGetter('internalTasks/getTimezone');
const route = useRoute();
const router = useRouter();

const assignee = computed(() => props.task.assignedTo || props.task.team);
const dueAtLabel = computed(() =>
  props.task.dueAt
    ? taskDueLabel(props.task, timezone.value, locale.value, t)
    : null
);

const onClick = event => {
  const path = frontendURL(
    taskUrl({ accountId: route.params.accountId, taskId: props.task.id })
  );
  if (event.metaKey || event.ctrlKey) {
    window.open(
      window.chatwootConfig.hostURL + path,
      '_blank',
      'noopener noreferrer nofollow'
    );
    return;
  }
  router.push({ path });
};
</script>

<template>
  <button
    type="button"
    class="w-full shrink-0 text-start rounded-lg border border-n-weak bg-n-background px-2 py-1.5 transition-colors hover:bg-n-alpha-1 dark:hover:bg-n-alpha-3 focus-visible:outline focus-visible:outline-2 focus-visible:outline-n-brand"
    :class="isActive ? 'outline outline-1 outline-n-brand' : ''"
    @click="onClick"
  >
    <div class="min-w-0 flex flex-col gap-1">
      <div class="flex items-start justify-between gap-1.5 min-w-0">
        <p class="m-0 text-sm font-medium text-n-slate-12 line-clamp-2 min-w-0">
          {{ task.title }}
        </p>
        <Avatar
          v-if="assignee?.name"
          v-tooltip.top="{
            content: assignee.name,
            popperClass: CHAT_ACTION_TOOLTIP_CLASS,
            always: true,
          }"
          class="shrink-0"
          :name="assignee.name"
          :src="task.assignedTo?.thumbnail"
          :size="20"
          :status="task.assignedTo?.availabilityStatus"
          hide-offline-status
          :rounded-full="Boolean(task.assignedTo)"
        />
      </div>
      <div
        v-if="task.conversation?.contactName"
        class="flex min-w-0 items-center gap-2 text-xs text-n-slate-11"
      >
        <Avatar
          :name="task.conversation.contactName"
          :src="task.conversation.thumbnail"
          :size="20"
          rounded-full
        />
        <span class="truncate">{{ task.conversation.contactName }}</span>
      </div>
      <div
        v-if="dueAtLabel || task.priority !== 'normal'"
        class="flex flex-wrap items-center gap-x-2 gap-y-1 text-xs text-n-slate-11"
      >
        <span
          v-if="dueAtLabel"
          :class="taskIsOverdue(task) ? 'text-n-ruby-11' : 'text-n-slate-11'"
        >
          {{ dueAtLabel }}
        </span>
        <span v-if="task.priority !== 'normal'" class="text-n-slate-12">
          {{ t(`INTERNAL_TASKS.PRIORITY.${task.priority.toUpperCase()}`) }}
        </span>
      </div>
    </div>
  </button>
</template>
