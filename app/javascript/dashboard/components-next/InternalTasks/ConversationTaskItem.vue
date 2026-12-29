<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import { useRoute } from 'vue-router';
import { useMapGetter } from 'dashboard/composables/store';
import { frontendURL, taskUrl } from 'dashboard/helper/URLHelper';
import { taskDueLabel, taskIsOverdue } from 'dashboard/helper/taskDates';
import Avatar from 'next/avatar/Avatar.vue';
import TeamIcon from 'next/TeamIcon.vue';
import TaskCompleteButton from './TaskCompleteButton.vue';

const props = defineProps({
  task: { type: Object, required: true },
  conversationId: { type: [String, Number], required: true },
});
const emit = defineEmits(['updated']);
const { t, locale } = useI18n();
const route = useRoute();
const timezone = useMapGetter('internalTasks/getTimezone');
const url = computed(() =>
  frontendURL(
    taskUrl({ accountId: route.params.accountId, taskId: props.task.id })
  )
);
</script>

<template>
  <div
    class="flex min-w-0 items-center gap-2 border-0 border-b border-solid border-n-weak py-2 last:border-b-0"
  >
    <TaskCompleteButton
      :task="task"
      :conversation-id="conversationId"
      @updated="emit('updated')"
    />
    <router-link
      :to="url"
      class="min-w-0 flex-1 truncate text-ctl text-n-slate-12 hover:text-n-blue-11"
    >
      {{ task.title }}
    </router-link>
    <span
      v-if="task.dueAt"
      class="shrink-0 whitespace-nowrap text-xs"
      :class="taskIsOverdue(task) ? 'text-n-ruby-11' : 'text-n-slate-11'"
    >
      {{ taskDueLabel(task, timezone, locale, t) }}
    </span>
    <Avatar
      v-if="task.assignedTo"
      :name="task.assignedTo.name"
      :src="task.assignedTo.thumbnail"
      :size="20"
      rounded-full
    />
    <TeamIcon v-else-if="task.team" :team="task.team" />
  </div>
</template>
