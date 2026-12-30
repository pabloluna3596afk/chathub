<script setup>
import { computed, onScopeDispose, ref, watch } from 'vue';
import { onKeyStroke, useElementSize, useMediaQuery } from '@vueuse/core';
import { useRoute, useRouter } from 'vue-router';
import { useI18n } from 'vue-i18n';
import { useStore, useMapGetter } from 'dashboard/composables/store';
import { useUISettings } from 'dashboard/composables/useUISettings';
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
  OPEN_TASK_STATUSES,
  TASK_UNDO_DURATION as UNDO_DURATION,
} from 'dashboard/helper/internalTaskUi';
import InternalTasksAPI from 'dashboard/api/internalTasks';
import CompactTable from 'next/compact-table/CompactTable.vue';
import ListToolbar from 'next/list-toolbar/ListToolbar.vue';
import TabBar from 'next/tabbar/TabBar.vue';
import Button from 'next/button/Button.vue';
import Avatar from 'next/avatar/Avatar.vue';
import LoadErrorNotice from 'next/LoadErrorNotice.vue';
import MenuPopover from 'next/dropdown-menu/MenuPopover.vue';
import TeamIcon from 'next/TeamIcon.vue';
import TaskPriority from './TaskPriority.vue';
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
const previousQuery = store.state?.internalTasks?.listQuery || {};
const defaultTab =
  previousQuery.assigned_to === 'me' || !previousQuery.page ? 0 : 2;
const { uiSettings, updateUISettings } = useUISettings();
const TAB_KEYS = ['mine', 'unclaimed', 'team'];
const tab = computed({
  get: () => {
    const key = TAB_KEYS.includes(route.query?.tab)
      ? route.query.tab
      : uiSettings.value.internal_tasks_tab;
    const index = TAB_KEYS.indexOf(key);
    if (index >= 0) return index;
    return previousQuery.unclaimed ? 1 : defaultTab;
  },
  set: index => {
    const key = TAB_KEYS[index];
    updateUISettings({ internal_tasks_tab: key }, { waitForServer: true });
    router.replace({ query: { ...route.query, tab: key } });
  },
});
const statuses = ref(previousQuery.status?.split(',') || []);
const priorities = ref(previousQuery.priority?.split(',') || []);
const teamIds = ref(previousQuery.team_id?.split(',').map(Number) || []);
const activeSort = ref(previousQuery.sort || 'due');
const activeOrdering = ref(previousQuery.order || '');
const mobile = useMediaQuery('(max-width: 767px)');
const selectedIds = ref([]);
const editingLayout = ref(null);
const loadError = ref(false);
const bulkBusy = ref(false);
const bulkResults = ref([]);
const bulkContext = ref({ agents: [], teams: [] });
const bulkAssignment = ref({ assignedToId: null, teamId: null });
const pageRequest = useAbortableRequest();
const TASK_PAGE_SIZE = 100;
const listElement = ref(null);
const { width: listWidth } = useElementSize(listElement);
const SELECTION_WIDTH_REM = 2.5;
const COLUMN_WIDTHS_REM = {
  title: 20,
  client: 9,
  due: 8,
  priority: 6,
  status: 7,
  assignee: 8,
};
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
const filteredCount = computed(() =>
  Object.values(groupCounts.value || {}).reduce((sum, count) => sum + count, 0)
);
const filterResultLabel = computed(() => {
  if (
    !statuses.value.length &&
    !priorities.value.length &&
    !teamIds.value.length
  )
    return '';
  if (statuses.value.some(status => !OPEN_TASK_STATUSES.includes(status))) {
    return t('INTERNAL_TASKS.LIST.RESULTS', filteredCount.value);
  }
  return t('LIST_TOOLBAR.COUNT_FILTERED', {
    n: filteredCount.value,
    total: tabs.value[tab.value].count,
  });
});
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
    multiple: true,
    value: teamIds.value,
    options: (teams.value || []).map(team => ({
      value: team.id,
      label: team.name,
      team,
    })),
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
  sort: activeSort.value,
  order: activeOrdering.value,
  ...(tab.value === 0 ? { assigned_to: 'me' } : {}),
  ...(tab.value === 1 ? { unclaimed: true } : {}),
  ...(statuses.value.length ? { status: statuses.value.join(',') } : {}),
  ...(priorities.value.length ? { priority: priorities.value.join(',') } : {}),
  ...(teamIds.value.length ? { team_id: teamIds.value.join(',') } : {}),
}));
const columns = computed(() => [
  {
    key: 'title',
    sortKey: 'title',
    label: t('INTERNAL_TASKS.LIST.TASK'),
    class: 'min-w-[13rem] w-1/2',
    detailClass: 'w-auto',
  },
  {
    key: 'client',
    sortKey: 'client',
    label: t('INTERNAL_TASKS.LIST.CLIENT'),
    class: 'min-w-[9rem] w-1/4',
    detailClass: 'w-[9rem]',
  },
  {
    key: 'due',
    sortKey: 'due',
    label: t('INTERNAL_TASKS.LIST.DUE'),
    class: 'min-w-[8rem] w-1/4',
    detailClass: 'w-[8rem]',
  },
  {
    key: 'priority',
    sortKey: 'priority',
    label: t('INTERNAL_TASKS.EDITOR.PRIORITY'),
    class: 'min-w-[5rem]',
    detailClass: 'w-[6rem]',
  },
  {
    key: 'status',
    sortKey: 'status',
    label: t('INTERNAL_TASKS.EDITOR.STATE'),
    class: 'min-w-[7rem]',
    detailClass: 'w-[7rem]',
  },
  ...(tab.value !== 0
    ? [
        {
          key: 'assignee',
          sortKey: 'assignee',
          label: t('INTERNAL_TASKS.LIST.ASSIGNEE'),
          class: 'min-w-[6rem]',
          detailClass: 'w-[8rem]',
        },
      ]
    : []),
]);
const visibleColumns = computed(() => {
  if (!Number(props.taskId) || mobile.value) return columns.value;
  const visible = [...columns.value];
  const rem = parseFloat(getComputedStyle(document.documentElement).fontSize);
  const requiredWidth = () =>
    (SELECTION_WIDTH_REM +
      visible.reduce((sum, column) => sum + COLUMN_WIDTHS_REM[column.key], 0)) *
    rem;
  const optionalColumns = ['client', 'status', 'assignee', 'priority'];
  while (requiredWidth() > listWidth.value && optionalColumns.length) {
    const key = optionalColumns.shift();
    const index = visible.findIndex(column => column.key === key);
    if (index >= 0) visible.splice(index, 1);
  }
  return visible.map(column => ({
    ...column,
    class: column.detailClass,
  }));
});
const rows = computed(() => {
  const sorted =
    activeSort.value === 'due' && activeOrdering.value !== '-'
      ? sortTasksForDay(tasks.value || [], timezone.value)
      : [...(tasks.value || [])];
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
const changeSort = ({ sort, order }) => {
  activeSort.value = sort;
  activeOrdering.value = order;
};
const sortSections = computed(() => [
  {
    items: columns.value.map(column => ({
      action: 'sort',
      value: column.sortKey,
      label: column.label,
      isSelected: activeSort.value === column.sortKey,
    })),
  },
  {
    items: ['', '-'].map(value => ({
      action: 'order',
      value,
      label: t(
        `CONTACTS_LAYOUT.HEADER.ACTIONS.ORDER.OPTIONS.${value ? 'DESCENDING' : 'ASCENDING'}`
      ),
      isSelected: activeOrdering.value === value,
    })),
  },
]);
const boardSortItems = computed(() =>
  [
    { value: 'due', label: t('INTERNAL_TASKS.LIST.DUE') },
    { value: 'priority', label: t('INTERNAL_TASKS.EDITOR.PRIORITY') },
    { value: 'updated', label: t('INTERNAL_TASKS.LIST.RECENT') },
  ].map(item => ({ ...item, isSelected: activeSort.value === item.value }))
);
const sortLabel = computed(
  () =>
    boardSortItems.value.find(item => item.value === activeSort.value)?.label ||
    columns.value.find(column => column.sortKey === activeSort.value)?.label
);
const selectedTasks = computed(() =>
  rows.value.filter(task => selectedIds.value.includes(task.id))
);
const toolbarFilters = computed(() => [
  filters.value[0],
  filters.value[2],
  filters.value[1],
  ...(mobile.value
    ? [
        {
          key: 'sort',
          label: t('CONTACTS_LAYOUT.HEADER.ACTIONS.SORT_BY.LABEL'),
          value: activeSort.value,
          defaultValue: 'due',
          persistent: true,
          options: [
            ...columns.value.map(column => ({
              value: column.sortKey,
              label: column.label,
            })),
            { value: 'updated', label: t('INTERNAL_TASKS.LIST.RECENT') },
          ],
        },
        {
          key: 'order',
          label: t('CONTACTS_LAYOUT.HEADER.ACTIONS.ORDER.LABEL'),
          value: activeOrdering.value,
          persistent: true,
          defaultValue: '',
          options: sortSections.value[1].items,
        },
      ]
    : []),
]);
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
watch(
  () => props.boardMode,
  () => {
    selectedIds.value = [];
  }
);
const changeFilter = (key, value) => {
  if (key === 'status') statuses.value = value;
  if (key === 'priority') priorities.value = value;
  if (key === 'team') teamIds.value = value;
  if (key === 'sort') activeSort.value = value;
  if (key === 'order') activeOrdering.value = value;
};
const clearFilters = () => {
  statuses.value = [];
  priorities.value = [];
  teamIds.value = [];
};
const openTask = task =>
  router.push({
    path: `${frontendURL(taskListPageURL({ accountId: route.params.accountId }))}/${task.id}`,
    query: route.query,
  });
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
    ref="listElement"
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
          :filters="toolbarFilters"
          @filter-change="changeFilter"
          @clear="clearFilters"
        >
          <template #filterExtra>
            <span
              v-if="filterResultLabel"
              role="status"
              class="shrink-0 whitespace-nowrap text-ctl tabular-nums text-n-slate-11"
              data-testid="task-filter-count"
            >
              {{ filterResultLabel }}
            </span>
            <MenuPopover
              v-if="boardMode && !mobile"
              chat-menu
              :menu-items="boardSortItems"
              @action="
                changeSort({
                  sort: $event.value,
                  order: $event.value === 'updated' ? '-' : '',
                })
              "
            >
              <template #trigger="{ toggle }">
                <Button
                  intent="secondary"
                  icon="i-lucide-arrow-down-up"
                  :label="sortLabel"
                  :aria-label="
                    t('CONTACTS_LAYOUT.HEADER.ACTIONS.SORT_BY.LABEL')
                  "
                  @click="toggle"
                />
              </template>
            </MenuPopover>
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
        :class="{
          '[&_table]:!w-full [&_table]:table-fixed': Number(taskId) && !mobile,
        }"
        :columns="visibleColumns"
        :rows="rows"
        :label="t('INTERNAL_TASKS.INBOX.TITLE')"
        :row-label="task => task.title"
        :is-loading="uiFlags.isFetchingList && !tasks.length"
        :group-by="activeSort === 'due' ? group : null"
        selectable
        reveal-selection
        :selected-ids="selectedIds"
        :active-row-id="Number(taskId)"
        :active-sort="activeSort"
        :active-ordering="activeOrdering"
        :select-all-label="t('INTERNAL_TASKS.LIST.SELECT_ALL')"
        :select-label="
          task => t('INTERNAL_TASKS.LIST.SELECT', { title: task.title })
        "
        fill
        clickable
        @row-click="openTask"
        @toggle-row="toggleRow"
        @toggle-all="toggleAll"
        @update:sort="changeSort"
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
        <template #leading-action="{ row }">
          <TaskCompleteButton :task="row" />
        </template>
        <template #title="{ row }">
          <span
            :data-tip="row.title"
            :class="{
              'line-through text-n-slate-10': row.status === 'completed',
            }"
          >
            {{ row.title }}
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
            <TaskPriority :priority="row.priority" />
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
                v-if="row.assignedTo"
                :name="row.assignedTo?.name || row.team.name"
                :src="row.assignedTo?.thumbnail"
                rounded-full
                :size="20"
              />
              <TeamIcon v-else-if="row.team" :team="row.team" />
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
              <TaskPriority :priority="row.priority" />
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
                v-if="row.assignedTo"
                :name="row.assignedTo?.name || row.team.name"
                :src="row.assignedTo?.thumbnail"
                rounded-full
                :size="20"
              />
              <TeamIcon v-else-if="row.team" :team="row.team" />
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
