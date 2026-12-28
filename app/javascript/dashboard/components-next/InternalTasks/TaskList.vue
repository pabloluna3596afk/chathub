<script setup>
import { computed, onScopeDispose, ref, watch } from 'vue';
import { onKeyStroke, useMediaQuery } from '@vueuse/core';
import { useRoute, useRouter } from 'vue-router';
import { useI18n } from 'vue-i18n';
import { vTooltip as vSelectionTooltip } from 'floating-vue';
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
import {
  ALL_TASK_STATUSES,
  TASK_UNDO_DURATION as UNDO_DURATION,
} from 'dashboard/helper/internalTaskUi';
import InternalTasksAPI from 'dashboard/api/internalTasks';
import { CHAT_ACTION_TOOLTIP_CLASS } from 'dashboard/helper/chatActionTooltip';
import { FLOATING_TOOLTIP_Z_INDEX } from 'dashboard/composables/useFloatingPanel';
import CompactTable from 'next/compact-table/CompactTable.vue';
import ListToolbar from 'next/list-toolbar/ListToolbar.vue';
import TabBar from 'next/tabbar/TabBar.vue';
import Button from 'next/button/Button.vue';
import Avatar from 'next/avatar/Avatar.vue';
import LoadErrorNotice from 'next/LoadErrorNotice.vue';
import TaskCompleteButton from './TaskCompleteButton.vue';
import TaskAssignmentPicker from './TaskAssignmentPicker.vue';
import TaskInlineCell from './TaskInlineCell.vue';
import TaskDatePicker from './TaskDatePicker.vue';

const props = defineProps({
  taskId: { type: [String, Number], default: 0 },
  showTaskList: { type: Boolean, default: true },
  boardMode: { type: Boolean, default: false },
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
const editingLayout = ref(null);
const loadError = ref(false);
const bulkBusy = ref(false);
const bulkResults = ref([]);
const bulkContext = ref({ agents: [], teams: [] });
const bulkAssignment = ref({ assignedToId: null, teamId: null });
const mobile = useMediaQuery('(max-width: 639px)');
const pageRequest = useAbortableRequest();
const TASK_PAGE_SIZE = 100;
const SELECTION_TOOLTIP_DELAY = 500;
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
  {
    key: 'priority',
    label: t('INTERNAL_TASKS.EDITOR.PRIORITY'),
    class: 'min-w-[5rem]',
  },
  {
    key: 'status',
    label: t('INTERNAL_TASKS.EDITOR.STATE'),
    class: 'min-w-[7rem]',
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
  const sorted = sortTasksForDay(tasks.value || [], timezone.value);
  if (!editingLayout.value) return sorted;
  const order = new Map(
    editingLayout.value.order.map((id, index) => [id, index])
  );
  return sorted.sort(
    (a, b) => (order.get(a.id) ?? Infinity) - (order.get(b.id) ?? Infinity)
  );
});
const failedResults = computed(() =>
  bulkResults.value.filter(result => !result.success)
);
const selectedTasks = computed(() =>
  rows.value.filter(task => selectedIds.value.includes(task.id))
);
const group = task =>
  editingLayout.value?.id === task.id
    ? editingLayout.value.group
    : taskDateGroup(task, timezone.value);
const onDateEditing = (task, open) => {
  editingLayout.value = open
    ? { id: task.id, group: group(task), order: rows.value.map(row => row.id) }
    : null;
};
const due = task => taskDueLabel(task, timezone.value, locale.value, t);
const refresh = async () => {
  if (props.boardMode) {
    store.commit('internalTasks/SET_LIST_QUERY', params.value);
    await store.dispatch('internalTasks/fetchTabCounts');
    return;
  }
  loadError.value = false;
  try {
    await store.dispatch('internalTasks/fetchAccountTasks', params.value);
  } catch {
    loadError.value = true;
  }
};
watch(
  [params, () => route.params.accountId, () => props.boardMode],
  () => {
    pageRequest.abort();
    selectedIds.value = [];
    editingLayout.value = null;
    store.commit('internalTasks/CLEAR_RETAINED_TASKS');
    refresh();
  },
  { immediate: true }
);
store.dispatch('teams/get');
watch(
  () => props.boardMode,
  () => {
    selecting.value = false;
    selectedIds.value = [];
  }
);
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
store.commit('internalTasks/SET_LIST_MOUNTED', true);
onScopeDispose(() => store.commit('internalTasks/SET_LIST_MOUNTED', false));
onKeyStroke('Escape', () => {
  selecting.value = false;
  selectedIds.value = [];
});
const bulkDate = async dueAt => {
  if (bulkBusy.value) return;
  bulkBusy.value = true;
  try {
    const ids = [...selectedIds.value];
    const results = await ids.reduce(async (pending, id) => {
      const done = await pending;
      try {
        await InternalTasksAPI.update(id, { due_at: dueAt });
        done.push({ id, success: true });
      } catch (error) {
        done.push({
          id,
          success: false,
          error:
            error.response?.data?.message || t('INTERNAL_TASKS.ERRORS.SAVE'),
        });
      }
      return done;
    }, Promise.resolve([]));
    bulkResults.value = results;
    selectedIds.value = results
      .filter(result => !result.success)
      .map(result => result.id);
    useAlert(
      t('INTERNAL_TASKS.LIST.BULK_RESULT', {
        done: ids.length - selectedIds.value.length,
        total: ids.length,
      })
    );
    await refresh();
    emit('updated');
  } finally {
    bulkBusy.value = false;
  }
};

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
          page: store.state.internalTasks.loadedPages + 1,
        },
        { signal }
      )
    );
    if (response)
      store.commit('internalTasks/SET_ACCOUNT_TASKS', {
        data: [...store.state.internalTasks.accountRecords, ...response.data],
        total: total.value,
        pages: store.state.internalTasks.loadedPages + 1,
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
      <div
        class="flex min-w-0 flex-wrap items-center justify-end gap-2 max-md:w-full"
      >
        <ListToolbar
          class="!w-auto [&>div:first-child]:max-md:w-auto"
          compact-filters
          :filters="filters"
          @filter-change="changeFilter"
          @clear="clearFilters"
        >
          <template #default>
            <Button
              v-selection-tooltip.bottom="{
                content: selecting
                  ? t('INTERNAL_TASKS.LIST.DONE')
                  : t('INTERNAL_TASKS.LIST.SELECT_MODE'),
                disabled: !mobile,
                popperClass: CHAT_ACTION_TOOLTIP_CLASS,
                html: false,
                zIndex: FLOATING_TOOLTIP_Z_INDEX,
                triggers: ['hover', 'focus', 'touch'],
                delay: { show: SELECTION_TOOLTIP_DELAY, hide: 0 },
              }"
              type="button"
              intent="secondary"
              class="shrink-0"
              icon="i-lucide-list-checks"
              :label="
                mobile
                  ? ''
                  : selecting
                    ? t('INTERNAL_TASKS.LIST.DONE')
                    : t('INTERNAL_TASKS.LIST.SELECT_MODE')
              "
              :aria-label="
                selecting
                  ? t('INTERNAL_TASKS.LIST.DONE')
                  : t('INTERNAL_TASKS.LIST.SELECT_MODE')
              "
              :aria-pressed="selecting"
              :disabled="boardMode"
              @click="
                selecting = !selecting;
                selectedIds = [];
              "
            />
          </template>
        </ListToolbar>
        <slot name="toolbar" />
      </div>
    </div>
    <slot v-if="boardMode" name="board" :params="params" />
    <template v-else>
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
        <TaskDatePicker
          :timezone="timezone"
          :label="t('INTERNAL_TASKS.LIST.CHANGE_DATE')"
          :disabled="bulkBusy"
          @update:model-value="bulkDate"
        />
      </div>
      <p
        v-for="result in failedResults"
        :key="result.id"
        role="status"
        class="m-0 text-xs text-n-ruby-11"
      >
        {{
          rows.find(task => task.id === result.id)?.title || `#${result.id}`
        }}:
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
            :class="
              groupKey === 'overdue' ? 'text-n-ruby-11' : 'text-n-slate-12'
            "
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
          <TaskCompleteButton :task="row" />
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
          <TaskInlineCell
            :task="row"
            field="due"
            :label="t('INTERNAL_TASKS.EDITOR.DUE')"
            @editing="onDateEditing(row, $event)"
          >
            <span
              class="block truncate"
              :class="taskIsOverdue(row) ? 'text-n-ruby-11' : 'text-n-slate-11'"
            >
              {{ due(row) }}
            </span>
          </TaskInlineCell>
        </template>
        <template #cell-priority="{ row }">
          <TaskInlineCell
            :task="row"
            field="priority"
            :label="t('INTERNAL_TASKS.EDITOR.PRIORITY')"
          >
            <span v-if="row.priority !== 'normal'" class="truncate">{{
              t(`INTERNAL_TASKS.PRIORITY.${row.priority.toUpperCase()}`)
            }}</span>
            <span
              v-else
              class="i-lucide-flag size-3.5 text-n-slate-9"
              aria-hidden="true"
            />
          </TaskInlineCell>
        </template>
        <template #cell-status="{ row }">
          <TaskInlineCell
            :task="row"
            field="status"
            :label="t('INTERNAL_TASKS.EDITOR.STATE')"
          >
            <span class="truncate">{{
              t(`INTERNAL_TASKS.STATUS.${row.status.toUpperCase()}`)
            }}</span>
          </TaskInlineCell>
        </template>
        <template #cell-assignee="{ row }">
          <TaskInlineCell
            :task="row"
            field="assignee"
            :label="t('INTERNAL_TASKS.EDITOR.ASSIGNEE')"
          >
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
          </TaskInlineCell>
        </template>
        <template #meta="{ row }">
          <span class="block truncate">
            {{ row.conversation.contactName }}
          </span>
          <TaskInlineCell
            :task="row"
            field="due"
            :label="t('INTERNAL_TASKS.EDITOR.DUE')"
            @editing="onDateEditing(row, $event)"
          >
            <span>{{ due(row) }}</span>
          </TaskInlineCell>
          <div class="flex items-center gap-2">
            <TaskInlineCell
              :task="row"
              field="priority"
              :label="t('INTERNAL_TASKS.EDITOR.PRIORITY')"
            >
              <span v-if="row.priority !== 'normal'">{{
                t(`INTERNAL_TASKS.PRIORITY.${row.priority.toUpperCase()}`)
              }}</span>
              <span
                v-else
                class="i-lucide-flag size-3.5 text-n-slate-9"
                aria-hidden="true"
              />
            </TaskInlineCell>
            <TaskInlineCell
              :task="row"
              field="status"
              :label="t('INTERNAL_TASKS.EDITOR.STATE')"
            >
              <span>{{
                t(`INTERNAL_TASKS.STATUS.${row.status.toUpperCase()}`)
              }}</span>
            </TaskInlineCell>
          </div>
          <TaskInlineCell
            :read-only="tab === 0"
            :task="row"
            field="assignee"
            :label="t('INTERNAL_TASKS.EDITOR.ASSIGNEE')"
          >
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
          </TaskInlineCell>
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
    </template>
  </div>
</template>
