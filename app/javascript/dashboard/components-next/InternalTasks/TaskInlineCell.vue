<script setup>
import { computed, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import { useStore, useMapGetter } from 'dashboard/composables/store';
import { useAlert } from 'dashboard/composables';
import { useInternalTaskPermissions } from 'dashboard/composables/useInternalTaskPermissions';
import { useInternalTaskActions } from 'dashboard/composables/useInternalTaskActions';
import { useAbortableRequest } from 'dashboard/composables/useAbortableRequest';
import InternalTasksAPI from 'dashboard/api/internalTasks';
import { ROW_ACTION_VISIBILITY } from 'next/compact-table/rowActionVisibility';
import MenuPopover from 'next/dropdown-menu/MenuPopover.vue';
import TaskDatePicker from './TaskDatePicker.vue';
import TaskAssignmentPicker from './TaskAssignmentPicker.vue';
import TaskStatusPicker from './TaskStatusPicker.vue';
import TaskPriority from './TaskPriority.vue';

const props = defineProps({
  task: { type: Object, required: true },
  field: { type: String, required: true },
  label: { type: String, required: true },
  readOnly: { type: Boolean, default: false },
});
const emit = defineEmits(['editing']);
const store = useStore();
const { t } = useI18n();
const timezone = useMapGetter('internalTasks/getTimezone');
const uiFlags = useMapGetter('internalTasks/getUIFlags');
const currentUser = useMapGetter('getCurrentUser');
const { canEdit } = useInternalTaskPermissions();
const editable = computed(() => !props.readOnly && canEdit(props.task));
const request = useAbortableRequest();
const context = ref({ agents: [], teams: [] });
const busy = ref(false);
let pendingPayload;
const { runAction } = useInternalTaskActions(computed(() => props.task));
const priorityItems = computed(() =>
  ['normal', 'high', 'urgent'].map(value => ({
    action: 'priority',
    value,
    label: t(`INTERNAL_TASKS.PRIORITY.${value.toUpperCase()}`),
    isSelected: props.task.priority === value,
  }))
);
const assignment = computed(() => ({
  assignedToId: props.task.assignedToId,
  teamId: props.task.teamId,
}));
const emptyAction = computed(
  () =>
    (props.field === 'due' && !props.task.dueAt) ||
    (props.field === 'priority' && props.task.priority === 'normal')
);
const triggerClass =
  'flex h-8 min-w-0 -mx-1 w-[calc(100%+0.5rem)] items-center gap-2 rounded-md px-1 text-start text-ctl hover:bg-n-alpha-2 focus-visible:outline focus-visible:outline-2 focus-visible:outline-n-brand';
const save = async payload => {
  if (!editable.value) return;
  if (busy.value) {
    pendingPayload = { ...pendingPayload, ...payload };
    return;
  }
  busy.value = true;
  try {
    const previous = store.state.internalTasks.accountRecords.find(
      task => task.id === props.task.id
    );
    const optimisticData = {
      ...previous,
      ...payload,
      ...('due_at' in payload
        ? {
            due_at: payload.due_at
              ? new Date(payload.due_at).getTime() / 1000
              : null,
          }
        : {}),
      ...('assigned_to_id' in payload
        ? {
            assigned_to:
              context.value.agents.find(
                agent => agent.id === payload.assigned_to_id
              ) || null,
            team:
              context.value.teams.find(team => team.id === payload.team_id) ||
              null,
          }
        : {}),
    };
    delete optimisticData.events;
    delete optimisticData.source_message;
    const updated = await store.dispatch('internalTasks/updateTask', {
      taskId: props.task.id,
      conversationId: props.task.conversation.id,
      payload,
      optimisticData,
    });
    const query = store.state.internalTasks.listQuery;
    const hidden =
      (query.assigned_to === 'me' &&
        updated.assigned_to_id !== currentUser.value.id) ||
      (query.unclaimed && updated.assigned_to_id) ||
      (query.team_id &&
        !query.team_id.split(',').includes(String(updated.team_id))) ||
      (query.priority &&
        !query.priority.split(',').includes(updated.priority)) ||
      (query.status && !query.status.split(',').includes(updated.status));
    if (hidden) useAlert(t('INTERNAL_TASKS.LIST.FILTER_NOTICE'));
  } catch (error) {
    useAlert(error.response?.data?.message || t('INTERNAL_TASKS.ERRORS.SAVE'));
  } finally {
    busy.value = false;
    if (pendingPayload) {
      const next = pendingPayload;
      pendingPayload = undefined;
      save(next);
    }
  }
};
const openAssignment = async toggle => {
  toggle();
  try {
    const response = await request.run(signal =>
      InternalTasksAPI.getContext(
        { conversation_id: props.task.conversation.id },
        { signal }
      )
    );
    if (response) context.value = response.data;
  } catch {
    useAlert(t('INTERNAL_TASKS.ERRORS.LOAD'));
  }
};
const changeState = attributes => {
  if (attributes.status === 'completed') runAction('completeTask');
  else save(attributes);
};
</script>

<template>
  <div v-if="editable" class="min-w-0" @click.stop @keydown.stop>
    <TaskDatePicker
      v-if="field === 'due'"
      :model-value="task.dueAt"
      :timezone="timezone"
      :label="label"
      @update:model-value="save({ due_at: $event })"
      @open-change="emit('editing', $event)"
    >
      <template #trigger="{ toggle, open }">
        <button
          type="button"
          :class="[triggerClass, emptyAction && !open && ROW_ACTION_VISIBILITY]"
          :aria-label="label"
          :aria-expanded="open"
          aria-haspopup="dialog"
          @click="toggle"
        >
          <slot />
        </button>
      </template>
    </TaskDatePicker>
    <TaskAssignmentPicker
      v-else-if="field === 'assignee'"
      :model-value="assignment"
      :agents="context.agents"
      :teams="context.teams"
      @update:model-value="
        save({ assigned_to_id: $event.assignedToId, team_id: $event.teamId })
      "
    >
      <template #trigger="{ toggle, open }">
        <button
          type="button"
          :class="[triggerClass, emptyAction && !open && ROW_ACTION_VISIBILITY]"
          :aria-label="label"
          :aria-expanded="open"
          aria-haspopup="dialog"
          @click="openAssignment(toggle)"
        >
          <slot />
        </button>
      </template>
    </TaskAssignmentPicker>
    <TaskStatusPicker
      v-else-if="field === 'status'"
      :task="task"
      :disabled="uiFlags.isUpdating"
      @change="changeState"
    >
      <template #trigger="{ toggle, open }">
        <button
          type="button"
          :class="[triggerClass, emptyAction && !open && ROW_ACTION_VISIBILITY]"
          :aria-label="label"
          :aria-expanded="open"
          aria-haspopup="dialog"
          @click="toggle"
        >
          <slot />
        </button>
      </template>
    </TaskStatusPicker>
    <MenuPopover
      v-else
      close-on-tab
      chat-menu
      :menu-items="priorityItems"
      :label="label"
      align="start"
      @action="save({ priority: $event.value })"
    >
      <template #label="{ item }">
        <TaskPriority :priority="item.value" />
      </template>
      <template #trigger="{ toggle, open }">
        <button
          v-tooltip.bottom="task.priority === 'normal' ? label : ''"
          type="button"
          :class="[triggerClass, emptyAction && !open && ROW_ACTION_VISIBILITY]"
          :aria-label="label"
          :aria-expanded="open"
          aria-haspopup="dialog"
          @click="toggle"
        >
          <slot />
        </button>
      </template>
    </MenuPopover>
  </div>
  <slot v-else-if="!emptyAction" />
</template>
