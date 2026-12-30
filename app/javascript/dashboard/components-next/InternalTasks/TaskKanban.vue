<script setup>
import { computed, nextTick, ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { useStore, useMapGetter } from 'dashboard/composables/store';
import { parseAPIErrorResponse } from 'dashboard/store/utils/api';
import { useDragDrop } from 'dashboard/composables/useDragDrop';
import { useInternalTaskActions } from 'dashboard/composables/useInternalTaskActions';
import { useInternalTaskPermissions } from 'dashboard/composables/useInternalTaskPermissions';
import { useAlert } from 'dashboard/composables';
import Spinner from 'dashboard/components-next/spinner/Spinner.vue';
import LoadErrorNotice from 'dashboard/components-next/LoadErrorNotice.vue';
import TaskKanbanCard from './TaskKanbanCard.vue';
import {
  KANBAN_COLUMNS,
  KANBAN_COLUMN,
  OPEN_TASK_STATUSES,
  kanbanColumnForTask,
  groupTasksByKanbanColumn,
} from 'dashboard/helper/internalTaskUi';

const props = defineProps({
  taskId: { type: [String, Number], default: 0 },
  isVisible: { type: Boolean, default: true },
  filters: { type: Object, default: () => ({}) },
});

const { t } = useI18n();
const store = useStore();
const boardTasks = useMapGetter('internalTasks/getAccountTasks');
const root = ref(null);
const draggingTask = ref(null);
const keyboardDrag = ref(false);
const dropColumn = ref(null);
const { canEdit } = useInternalTaskPermissions();
const actionTask = ref(null);
const { uiFlags, changeStatus } = useInternalTaskActions(actionTask);
const canDrop = (task, column) =>
  canEdit(task) &&
  column !== KANBAN_COLUMN.UNASSIGNED &&
  column !== kanbanColumnForTask(task) &&
  (Boolean(task.assignedToId) || column === KANBAN_COLUMN.COMPLETED);
const canDrag = task => KANBAN_COLUMNS.some(column => canDrop(task, column));
const isFetching = ref(false);
const loadError = ref(null);
const hasLoadError = ref(false);
const hasLoaded = ref(false);
const selectedTaskId = computed(() => Number(props.taskId) || 0);

const columns = computed(() =>
  KANBAN_COLUMNS.map(key => ({
    key,
    label: t(`INTERNAL_TASKS.KANBAN.COLUMNS.${key.toUpperCase()}`),
  }))
);

const groupedTasks = computed(() => groupTasksByKanbanColumn(boardTasks.value));

const fetchBoard = async () => {
  isFetching.value = true;
  try {
    const filters = { ...props.filters };
    delete filters.page;
    await store.dispatch('internalTasks/fetchAccountTasks', filters);
    hasLoaded.value = true;
    hasLoadError.value = false;
  } catch (error) {
    loadError.value = parseAPIErrorResponse(error);
    hasLoadError.value = true;
  } finally {
    isFetching.value = false;
  }
};

const refresh = () => {
  if (!props.isVisible) return;
  fetchBoard();
  store.dispatch('internalTasks/fetchTabCounts');
};

watch(
  [() => props.isVisible, () => props.filters],
  ([isVisible]) => {
    if (!isVisible) return;
    fetchBoard();
  },
  { immediate: true }
);

const focusCard = async (id, column) => {
  await nextTick();
  if (document.activeElement !== document.body) return;
  const target =
    root.value?.querySelector(`[data-task-id="${id}"] button`) ||
    root.value?.querySelector(`[data-task-column="${column}"] h2`);
  target?.focus({ preventScroll: true });
};
const onDrop = async ({ id, toGroup }) => {
  const task = boardTasks.value.find(row => row.id === id);
  if (!task || !canDrop(task, toGroup) || uiFlags.value.isUpdating) return;
  const restoreFocus = keyboardDrag.value;
  actionTask.value = task;
  const response = await changeStatus(toGroup);
  if (restoreFocus) await focusCard(id, toGroup);
  if (!response) return;
  const allowedStatuses =
    props.filters.status?.split(',') || OPEN_TASK_STATUSES;
  if (!allowedStatuses.includes(response.status)) {
    useAlert(t('INTERNAL_TASKS.LIST.FILTER_NOTICE'));
  }
};
useDragDrop({
  disabled: () => isFetching.value || uiFlags.value.isUpdating,
  reorderWithinGroup: false,
  dropPosition: 'start',
  animation: 140,
  easing: 'cubic-bezier(.2,0,0,1)',
  getItems: () =>
    [...root.value.querySelectorAll('[data-task-id]')].map(element => {
      const task = boardTasks.value.find(
        row => row.id === Number(element.dataset.taskId)
      );
      return {
        id: task.id,
        element,
        activator: element.querySelector('[data-drag-trigger]'),
        group: kanbanColumnForTask(task),
        index: groupedTasks.value[kanbanColumnForTask(task)].findIndex(
          row => row.id === task.id
        ),
        data: { task },
        disabled: { draggable: !canDrag(task), droppable: true },
      };
    }),
  getZones: () =>
    [...root.value.querySelectorAll('[data-task-column]')].map(element => ({
      id: `task-column:${element.dataset.taskColumn}`,
      element,
      container: element.querySelector('[data-task-list]'),
      data: { group: element.dataset.taskColumn },
      accept: source => canDrop(source.data.task, element.dataset.taskColumn),
    })),
  accessibility: {
    screenReaderInstructions: {
      draggable: t('INTERNAL_TASKS.KANBAN.DRAG_INSTRUCTIONS'),
    },
    announcements: {
      dragstart: () => t('INTERNAL_TASKS.KANBAN.DRAG_STARTED'),
      dragend: event =>
        event.canceled
          ? t('INTERNAL_TASKS.KANBAN.DRAG_CANCELED')
          : t('INTERNAL_TASKS.KANBAN.DRAG_FINISHED'),
    },
  },
  onDragStart: ({ task }, activatorEvent) => {
    keyboardDrag.value = activatorEvent instanceof KeyboardEvent;
    draggingTask.value = task;
  },
  onDragOver: ({ group }) => {
    dropColumn.value = group;
  },
  onDrop,
  onDragEnd: () => {
    if (keyboardDrag.value) {
      focusCard(draggingTask.value.id, kanbanColumnForTask(draggingTask.value));
    }
    draggingTask.value = null;
    keyboardDrag.value = false;
    dropColumn.value = null;
  },
});

defineExpose({ refresh });
</script>

<template>
  <div
    ref="root"
    class="relative flex min-h-0 w-full min-w-0 flex-1 flex-col bg-n-surface-1"
    :aria-busy="isFetching"
  >
    <div
      v-if="isFetching && !hasLoaded && !hasLoadError"
      class="flex justify-center py-16"
      aria-hidden="true"
      inert
    >
      <Spinner />
    </div>

    <main v-else class="flex-1 min-h-0 overflow-hidden" :aria-busy="isFetching">
      <LoadErrorNotice
        v-if="hasLoadError && !hasLoaded"
        :title="$t('INTERNAL_TASKS.KANBAN.LOAD_ERROR')"
        :message="loadError"
        :retry-label="$t('INTERNAL_TASKS.KANBAN.RETRY')"
        :retrying="isFetching"
        @retry="fetchBoard"
      />
      <div v-else class="flex h-full min-h-0 flex-col">
        <LoadErrorNotice
          v-if="hasLoadError"
          compact
          :title="$t('INTERNAL_TASKS.KANBAN.LOAD_ERROR')"
          :message="loadError"
          :retry-label="$t('INTERNAL_TASKS.KANBAN.RETRY')"
          :retrying="isFetching"
          @retry="fetchBoard"
        />
        <div class="flex-1 min-h-0 overflow-x-auto overflow-y-hidden py-2">
          <div class="flex gap-2 h-full min-h-0 min-w-full">
            <section
              v-for="column in columns"
              :key="column.key"
              :data-task-column="column.key"
              :aria-disabled="
                draggingTask ? !canDrop(draggingTask, column.key) : undefined
              "
              :class="
                draggingTask && !canDrop(draggingTask, column.key)
                  ? 'opacity-50 cursor-not-allowed'
                  : dropColumn === column.key
                    ? 'bg-n-alpha-2'
                    : ''
              "
              class="flex flex-1 basis-0 flex-col min-w-60 h-full min-h-0 rounded-lg border border-n-slate-3"
            >
              <header
                class="flex items-center justify-between gap-2 px-2.5 h-9 border-b border-n-slate-3"
              >
                <h2
                  tabindex="-1"
                  class="text-sm font-medium text-n-slate-12 truncate"
                >
                  {{ column.label }}
                </h2>
                <span
                  class="shrink-0 px-2 py-0.5 rounded-md bg-n-slate-3 text-xxs text-n-slate-12"
                >
                  {{ groupedTasks[column.key].length }}
                </span>
              </header>

              <div
                v-overlay-scrollbar
                class="flex-1 min-h-0 overflow-y-auto p-1.5"
              >
                <div data-task-list class="flex min-h-12 flex-col gap-1.5">
                  <p
                    v-if="!groupedTasks[column.key].length"
                    class="px-2 py-6 text-center text-xs text-n-slate-11"
                  >
                    {{ $t('INTERNAL_TASKS.KANBAN.EMPTY_COLUMN') }}
                  </p>
                  <div
                    v-for="task in groupedTasks[column.key]"
                    :key="task.id"
                    :data-task-id="task.id"
                    class="shrink-0 rounded-lg [&[data-dnd-placeholder]]:bg-n-alpha-2 [&[data-dnd-placeholder]>button]:opacity-0 [&[data-dnd-dragging]]:shadow-2xl"
                  >
                    <TaskKanbanCard
                      :task="task"
                      :sort="filters.sort || 'due'"
                      :is-active="task.id === selectedTaskId"
                      :draggable="
                        canDrag(task) && !isFetching && !uiFlags.isUpdating
                      "
                    />
                  </div>
                </div>
              </div>
            </section>
          </div>
        </div>
      </div>
    </main>
  </div>
</template>
