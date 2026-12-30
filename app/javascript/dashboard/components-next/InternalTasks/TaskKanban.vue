<script setup>
import { computed, ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { useStore } from 'dashboard/composables/store';
import { parseAPIErrorResponse } from 'dashboard/store/utils/api';
import camelcaseKeys from 'camelcase-keys';
import Spinner from 'dashboard/components-next/spinner/Spinner.vue';
import LoadErrorNotice from 'dashboard/components-next/LoadErrorNotice.vue';
import TaskKanbanCard from './TaskKanbanCard.vue';
import InternalTasksAPI from 'dashboard/api/internalTasks';
import {
  KANBAN_COLUMNS,
  groupTasksByKanbanColumn,
} from 'dashboard/helper/internalTaskUi';

const props = defineProps({
  taskId: { type: [String, Number], default: 0 },
  isVisible: { type: Boolean, default: true },
  filters: { type: Object, default: () => ({}) },
});

const { t } = useI18n();
const store = useStore();
const boardTasks = ref([]);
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
    const { data } = await InternalTasksAPI.getTasks(filters);
    boardTasks.value = camelcaseKeys(data, { deep: true });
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

defineExpose({ refresh });
</script>

<template>
  <div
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
              class="flex flex-1 basis-0 flex-col min-w-60 h-full min-h-0 rounded-lg border border-n-slate-3"
            >
              <header
                class="flex items-center justify-between gap-2 px-2.5 h-9 border-b border-n-slate-3"
              >
                <h2 class="text-sm font-medium text-n-slate-12 truncate">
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
                class="flex-1 min-h-0 overflow-y-auto p-1.5 flex flex-col gap-1.5"
              >
                <p
                  v-if="!groupedTasks[column.key].length"
                  class="px-2 py-6 text-center text-xs text-n-slate-11"
                >
                  {{ $t('INTERNAL_TASKS.KANBAN.EMPTY_COLUMN') }}
                </p>
                <TaskKanbanCard
                  v-for="task in groupedTasks[column.key]"
                  :key="task.id"
                  :task="task"
                  :sort="filters.sort || 'due'"
                  :is-active="task.id === selectedTaskId"
                />
              </div>
            </section>
          </div>
        </div>
      </div>
    </main>
  </div>
</template>
