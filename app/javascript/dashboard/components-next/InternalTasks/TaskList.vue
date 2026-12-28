<script setup>
import { computed, onScopeDispose, ref, watch } from 'vue';
import { useRoute, useRouter } from 'vue-router';
import { useI18n } from 'vue-i18n';
import { useStore, useMapGetter } from 'dashboard/composables/store';
import { useAbortableRequest } from 'dashboard/composables/useAbortableRequest';
import { useAlert } from 'dashboard/composables';
import { frontendURL, taskListPageURL } from 'dashboard/helper/URLHelper';
import {
  sortTasksForDay,
  taskDateGroup,
  taskDueLabel,
  taskIsOverdue,
} from 'dashboard/helper/taskDates';
import { ALL_TASK_STATUSES } from 'dashboard/helper/internalTaskUi';
import InternalTasksAPI from 'dashboard/api/internalTasks';
import camelcaseKeys from 'camelcase-keys';
import CompactTable from 'next/compact-table/CompactTable.vue';
import ListToolbar from 'next/list-toolbar/ListToolbar.vue';
import TabBar from 'next/tabbar/TabBar.vue';
import Button from 'next/button/Button.vue';
import Avatar from 'next/avatar/Avatar.vue';
import LoadErrorNotice from 'next/LoadErrorNotice.vue';
import TaskCompleteButton from './TaskCompleteButton.vue';
import TaskAssignmentPicker from './TaskAssignmentPicker.vue';

defineProps({
  taskId: { type: [String, Number], default: 0 },
  showTaskList: { type: Boolean, default: true },
});
const emit = defineEmits(['create', 'updated']);
const store = useStore();
const router = useRouter();
const route = useRoute();
const { t, locale } = useI18n();
const tasks = useMapGetter('internalTasks/getAccountTasks');
const counts = useMapGetter('internalTasks/getTabCounts');
const total = useMapGetter('internalTasks/getTotal');
const groupCounts = useMapGetter('internalTasks/getGroupCounts');
const timezone = useMapGetter('internalTasks/getTimezone');
const teams = useMapGetter('teams/getTeams');
const uiFlags = useMapGetter('internalTasks/getUIFlags');
const tab = ref(0);
const statuses = ref([]);
const priorities = ref([]);
const teamId = ref('all');
const selecting = ref(false);
const selectedIds = ref([]);
const loadError = ref(false);
const bulkBusy = ref(false);
const bulkResults = ref([]);
const bulkContext = ref({ agents: [], teams: [] });
const bulkAssignment = ref({ assignedToId: null, teamId: null });
const completedRows = ref(new Map());
const completionTimers = new Map();
const pageRequest = useAbortableRequest();
const TASK_PAGE_SIZE = 100;
const UNDO_DURATION = 8000;
const tabs = computed(() => [
  {
    label: t('INTERNAL_TASKS.LIST.MINE'),
    count: counts.value?.mine || 0,
    showZero: true,
  },
  {
    label: t('INTERNAL_TASKS.LIST.UNCLAIMED'),
    count: counts.value?.unclaimed || 0,
    showZero: true,
  },
  {
    label: t('INTERNAL_TASKS.LIST.TEAM'),
    count: counts.value?.all || 0,
    showZero: true,
  },
]);
const filters = computed(() => [
  {
    key: 'status',
    label: t('INTERNAL_TASKS.EDITOR.STATE'),
    icon: 'i-lucide-circle-dashed',
    multiple: true,
    value: statuses.value,
    options: ALL_TASK_STATUSES.map(value => ({
      value,
      label: t(`INTERNAL_TASKS.STATUS.${value.toUpperCase()}`),
    })),
  },
  {
    key: 'team',
    label: t('INTERNAL_TASKS.LIST.TEAM'),
    icon: 'i-lucide-users',
    value: teamId.value,
    options: [
      { value: 'all', label: t('INTERNAL_TASKS.FORM.ALL_TEAMS') },
      ...(teams.value || []).map(team => ({
        value: team.id,
        label: team.name,
      })),
    ],
  },
  {
    key: 'priority',
    label: t('INTERNAL_TASKS.EDITOR.PRIORITY'),
    icon: 'i-lucide-flag',
    multiple: true,
    value: priorities.value,
    options: ['normal', 'high', 'urgent'].map(value => ({
      value,
      label: t(`INTERNAL_TASKS.PRIORITY.${value.toUpperCase()}`),
    })),
  },
]);
const params = computed(() => ({
  page: 1,
  ...(tab.value === 0 ? { assigned_to: 'me' } : {}),
  ...(tab.value === 1 ? { unclaimed: true } : {}),
  ...(statuses.value.length ? { status: statuses.value.join(',') } : {}),
  ...(priorities.value.length ? { priority: priorities.value.join(',') } : {}),
  ...(teamId.value !== 'all' ? { team_id: teamId.value } : {}),
}));
const columns = computed(() => [
  {
    key: 'title',
    label: t('INTERNAL_TASKS.LIST.TASK'),
    class: 'min-w-[13rem] w-1/2',
  },
  {
    key: 'client',
    label: t('INTERNAL_TASKS.LIST.CLIENT'),
    class: 'min-w-[9rem] w-1/4',
  },
  {
    key: 'due',
    label: t('INTERNAL_TASKS.LIST.DUE'),
    class: 'min-w-[8rem] w-1/4',
  },
  ...(tab.value !== 0
    ? [
        {
          key: 'assignee',
          label: t('INTERNAL_TASKS.LIST.ASSIGNEE'),
          class: 'min-w-[6rem]',
        },
      ]
    : []),
]);
const rows = computed(() => {
  const records = new Map((tasks.value || []).map(task => [task.id, task]));
  completedRows.value.forEach((task, id) => records.set(id, task));
  return sortTasksForDay([...records.values()], timezone.value);
});
const failedResults = computed(() =>
  bulkResults.value.filter(result => !result.success)
);
const selectedTasks = computed(() =>
  rows.value.filter(task => selectedIds.value.includes(task.id))
);
const group = task => taskDateGroup(task, timezone.value);
const due = task => taskDueLabel(task, timezone.value, locale.value, t);
const refresh = async () => {
  loadError.value = false;
  try {
    await store.dispatch('internalTasks/fetchAccountTasks', params.value);
  } catch {
    loadError.value = true;
  }
};
watch(
  [params, () => route.params.accountId],
  () => {
    pageRequest.abort();
    selectedIds.value = [];
    completedRows.value.clear();
    refresh();
  },
  { immediate: true }
);
store.dispatch('teams/get');
const changeFilter = (key, value) => {
  if (key === 'status') statuses.value = value;
  if (key === 'priority') priorities.value = value;
  if (key === 'team') teamId.value = value;
};
const clearFilters = () => {
  statuses.value = [];
  priorities.value = [];
  teamId.value = 'all';
};
const openTask = task =>
  router.push(
    `${frontendURL(taskListPageURL({ accountId: route.params.accountId }))}/${task.id}`
  );
const toggleRow = ({ id, value }) => {
  selectedIds.value = value
    ? [...new Set([...selectedIds.value, id])]
    : selectedIds.value.filter(item => item !== id);
};
const toggleAll = value => {
  selectedIds.value = value
    ? rows.value.slice(0, TASK_PAGE_SIZE).map(task => task.id)
    : [];
};
const forgetCompletion = id => {
  completedRows.value.delete(id);
  clearTimeout(completionTimers.get(id));
  completionTimers.delete(id);
};
const showCompletion = data => {
  const task = camelcaseKeys(data, { deep: true });
  completedRows.value.set(task.id, task);
  clearTimeout(completionTimers.get(task.id));
  completionTimers.set(
    task.id,
    setTimeout(() => forgetCompletion(task.id), UNDO_DURATION)
  );
};
onScopeDispose(() => completionTimers.forEach(clearTimeout));

watch(selectedTasks, async selected => {
  if (!selected.length) return;
  try {
    const contexts = await Promise.all(
      [...new Set(selected.map(task => task.conversation.id))].map(
        conversationId =>
          InternalTasksAPI.getContext({ conversation_id: conversationId })
      )
    );
    bulkContext.value = {
      agents: contexts[0].data.agents.filter(agent =>
        contexts.every(item =>
          item.data.agents.some(value => value.id === agent.id)
        )
      ),
      teams: contexts[0].data.teams.filter(team =>
        contexts.every(item =>
          item.data.teams.some(value => value.id === team.id)
        )
      ),
    };
  } catch {
    bulkContext.value = { agents: [], teams: [] };
  }
});
const bulk = async (operation, assignment) => {
  if (bulkBusy.value || !selectedIds.value.length) return;
  bulkBusy.value = true;
  try {
    const { data } = await InternalTasksAPI.bulk(
      selectedIds.value,
      operation,
      assignment
        ? {
            assigned_to_id: assignment.assignedToId,
            team_id: assignment.teamId,
          }
        : {}
    );
    bulkResults.value = data.results;
    const done = data.results.filter(result => result.success).length;
    selectedIds.value = data.results
      .filter(result => !result.success)
      .map(result => result.id);
    const completed = data.results.filter(
      result => result.success && result.completion_event_id
    );
    useAlert(
      t('INTERNAL_TASKS.LIST.BULK_RESULT', {
        done,
        total: data.results.length,
      }),
      completed.length
        ? {
            type: 'callback',
            message: t('INTERNAL_TASKS.EDITOR.UNDO'),
            duration: UNDO_DURATION,
            onClick: async () => {
              const results = await Promise.allSettled(
                completed.map(result =>
                  InternalTasksAPI.undo(result.id, result.completion_event_id)
                )
              );
              const restored = results.filter(
                result => result.status === 'fulfilled'
              ).length;
              useAlert(
                t('INTERNAL_TASKS.LIST.BULK_RESULT', {
                  done: restored,
                  total: completed.length,
                })
              );
              await refresh();
              emit('updated');
            },
          }
        : null
    );
    await refresh();
    emit('updated');
  } catch {
    useAlert(t('INTERNAL_TASKS.ERRORS.SAVE'));
  } finally {
    bulkBusy.value = false;
  }
};
const more = async () => {
  try {
    const response = await pageRequest.run(signal =>
      InternalTasksAPI.getTasks(
        {
          ...params.value,
          page: Math.floor(tasks.value.length / TASK_PAGE_SIZE) + 1,
        },
        { signal }
      )
    );
    if (response)
      store.commit('internalTasks/SET_ACCOUNT_TASKS', {
        data: [...store.state.internalTasks.accountRecords, ...response.data],
        total: total.value,
      });
  } catch {
    loadError.value = true;
  }
};
defineExpose({
  refresh,
  refreshCounts: () => store.dispatch('internalTasks/fetchTabCounts'),
});
</script>

<template>
  <div
    v-if="showTaskList"
    class="flex h-full min-h-0 min-w-0 flex-1 flex-col gap-3"
  >
    <div class="flex flex-wrap items-center justify-between gap-2">
      <TabBar
        :tabs="tabs"
        :initial-active-tab="tab"
        :group-label="t('INTERNAL_TASKS.INBOX.TITLE')"
        @tab-changed="tab = tabs.indexOf($event)"
      />
      <div class="flex min-w-0 items-center gap-2">
        <Button
          type="button"
          intent="tertiary"
          icon="i-lucide-list-checks"
          :aria-label="t('INTERNAL_TASKS.LIST.SELECT_ALL')"
          :aria-pressed="selecting"
          @click="
            selecting = !selecting;
            selectedIds = [];
          "
        />
        <ListToolbar
          compact-filters
          :filters="filters"
          @filter-change="changeFilter"
          @clear="clearFilters"
        />
      </div>
    </div>
    <div
      v-if="selectedIds.length"
      class="flex flex-wrap items-center gap-2 rounded-lg bg-n-slate-2 p-2 text-ctl"
    >
      <span class="me-auto font-medium text-n-slate-12">{{
        t('INTERNAL_TASKS.LIST.SELECTED', { count: selectedIds.length })
      }}</span>
      <TaskAssignmentPicker
        :model-value="bulkAssignment"
        :agents="bulkContext.agents"
        :teams="bulkContext.teams"
        :label="t('INTERNAL_TASKS.LIST.ASSIGN')"
        :disabled="bulkBusy"
        @update:model-value="bulk('assign', $event)"
      />
      <Button
        type="button"
        intent="secondary"
        :label="t('INTERNAL_TASKS.EDITOR.COMPLETE')"
        :disabled="bulkBusy"
        @click="bulk('complete')"
      />
    </div>
    <p
      v-for="result in failedResults"
      :key="result.id"
      role="status"
      class="m-0 text-xs text-n-ruby-11"
    >
      {{ rows.find(task => task.id === result.id)?.title || `#${result.id}` }}:
      {{ result.error }}
    </p>
    <LoadErrorNotice
      v-if="loadError"
      :title="t('INTERNAL_TASKS.ERRORS.LOAD')"
      :compact="Boolean(tasks.length)"
      @retry="refresh"
    />
    <CompactTable
      v-if="!loadError || tasks.length"
      :columns="columns"
      :rows="rows"
      :label="t('INTERNAL_TASKS.INBOX.TITLE')"
      :row-label="task => task.title"
      :is-loading="uiFlags.isFetchingList && !tasks.length"
      :group-by="group"
      :selectable="selecting"
      :selected-ids="selecting ? selectedIds : [Number(taskId)]"
      :select-all-label="t('INTERNAL_TASKS.LIST.SELECT_ALL')"
      :select-label="
        task => t('INTERNAL_TASKS.LIST.SELECT', { title: task.title })
      "
      fill
      clickable
      @row-click="openTask"
      @toggle-row="toggleRow"
      @toggle-all="toggleAll"
    >
      <template #group="{ group: groupKey, count }">
        <span
          class="inline-flex items-center gap-2"
          :class="groupKey === 'overdue' ? 'text-n-ruby-11' : 'text-n-slate-12'"
        >
          <span>
            {{ t(`INTERNAL_TASKS.GROUPS.${groupKey.toUpperCase()}`) }}
          </span>
          <span
            class="rounded px-1.5 text-xs font-normal tabular-nums"
            :class="
              groupKey === 'overdue'
                ? 'bg-n-ruby-3 text-n-ruby-11'
                : 'bg-n-slate-3 text-n-slate-11'
            "
          >
            {{ groupCounts?.[groupKey] ?? count }}
          </span>
        </span>
      </template>
      <template v-if="!selecting" #leading-action="{ row }">
        <TaskCompleteButton
          :task="row"
          @updated="forgetCompletion(row.id)"
          @completed="showCompletion"
        />
      </template>
      <template #title="{ row }">
        <span class="inline-flex min-w-0 items-center gap-2">
          <span
            class="truncate"
            :class="{
              'line-through text-n-slate-10': row.status === 'completed',
            }"
          >
            {{ row.title }}
          </span>
          <span
            v-if="row.priority !== 'normal'"
            class="shrink-0 rounded-md px-1.5 py-0.5 text-xs font-normal"
            :class="
              row.priority === 'urgent'
                ? 'bg-n-ruby-3 text-n-ruby-11'
                : 'bg-n-amber-3 text-n-amber-11'
            "
          >
            {{ t(`INTERNAL_TASKS.PRIORITY.${row.priority.toUpperCase()}`) }}
          </span>
          <span
            v-if="row.status === 'blocked'"
            class="shrink-0 rounded-md bg-n-amber-3 px-1.5 py-0.5 text-xs font-normal text-n-amber-11"
          >
            {{ t('INTERNAL_TASKS.STATUS.BLOCKED') }}
          </span>
        </span>
      </template>
      <template #cell-client="{ row }">
        <span class="flex min-w-0 items-center gap-2">
          <Avatar
            :name="row.conversation.contactName"
            :src="row.conversation.thumbnail"
            :size="20"
            rounded-full
          />
          <span class="truncate">
            {{ row.conversation.contactName }}
          </span>
        </span>
      </template>
      <template #cell-due="{ row }">
        <span
          class="block truncate"
          :class="taskIsOverdue(row) ? 'text-n-ruby-11' : 'text-n-slate-11'"
        >
          {{ due(row) }}
        </span>
      </template>
      <template #cell-assignee="{ row }">
        <span class="flex min-w-0 items-center gap-2">
          <Avatar
            v-if="row.assignedTo || row.team"
            :name="row.assignedTo?.name || row.team.name"
            :src="row.assignedTo?.thumbnail"
            :rounded-full="Boolean(row.assignedTo)"
            :size="20"
          />
          <span class="truncate">{{
            row.assignedTo?.name ||
            row.team?.name ||
            t('INTERNAL_TASKS.ASSIGNER.NONE')
          }}</span>
        </span>
      </template>
      <template #meta="{ row }">
        <span class="block truncate">
          {{ row.conversation.contactName }} &middot; {{ due(row) }}
        </span>
        <span class="flex min-w-0 items-center gap-2">
          <Avatar
            v-if="row.assignedTo || row.team"
            :name="row.assignedTo?.name || row.team.name"
            :src="row.assignedTo?.thumbnail"
            :rounded-full="Boolean(row.assignedTo)"
            :size="20"
          />
          <span class="truncate">{{
            row.assignedTo?.name ||
            row.team?.name ||
            t('INTERNAL_TASKS.ASSIGNER.NONE')
          }}</span>
        </span>
      </template>
      <template #empty>
        <h2 class="m-0 text-sm font-medium text-n-slate-12">
          {{ t('INTERNAL_TASKS.LIST.EMPTY_TITLE') }}
        </h2>
        <p class="m-0 text-ctl text-n-slate-11">
          {{ t('INTERNAL_TASKS.LIST.EMPTY') }}
        </p>
        <Button
          type="button"
          intent="secondary"
          :label="t('INTERNAL_TASKS.FORM.DIALOG_TITLE')"
          @click="emit('create')"
        />
      </template>
    </CompactTable>
    <Button
      v-if="tasks.length < total"
      type="button"
      intent="tertiary"
      class="self-center"
      :label="t('INTERNAL_TASKS.LIST.LOAD_MORE')"
      :is-loading="pageRequest.isPending.value"
      @click="more"
    />
  </div>
</template>
