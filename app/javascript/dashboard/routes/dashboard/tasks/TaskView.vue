<script setup>
import { computed, ref } from 'vue';
import { useRoute, useRouter, onBeforeRouteLeave } from 'vue-router';
import { useWindowSize } from '@vueuse/core';
import { useI18n } from 'vue-i18n';
import { useStore } from 'dashboard/composables/store';
import { useUISettings } from 'dashboard/composables/useUISettings';
import { frontendURL, taskListPageURL } from 'dashboard/helper/URLHelper';
import Button from 'next/button/Button.vue';
import TabBar from 'next/tabbar/TabBar.vue';
import TaskList from 'next/InternalTasks/TaskList.vue';
import TaskKanban from 'next/InternalTasks/TaskKanban.vue';
import TaskDetail from 'next/InternalTasks/TaskDetail.vue';
import ConversationTaskForm from 'next/InternalTasks/ConversationTaskForm.vue';

const props = defineProps({ taskId: { type: [String, Number], default: 0 } });
const { t } = useI18n();
const store = useStore();
const route = useRoute();
const router = useRouter();
const { width } = useWindowSize();
const mobile = computed(() => width.value < 768);
const selected = computed(() => Boolean(Number(props.taskId)));
const { uiSettings, updateUISettings } = useUISettings();
const showBoard = computed({
  get: () =>
    (['list', 'board'].includes(route.query.view)
      ? route.query.view
      : uiSettings.value.internal_tasks_view) === 'board',
  set: value => {
    const view = value ? 'board' : 'list';
    updateUISettings({ internal_tasks_view: view }, { waitForServer: true });
    router.replace({ query: { ...route.query, view } });
  },
});
const board = ref(null);
const form = ref(null);
const basePath = computed(() =>
  frontendURL(taskListPageURL({ accountId: route.params.accountId }))
);
const viewItems = computed(() => [
  {
    action: 'list',
    label: t('INTERNAL_TASKS.LIST.LIST'),
    icon: 'i-lucide-list',
    isSelected: !showBoard.value,
  },
  {
    action: 'board',
    label: t('INTERNAL_TASKS.LIST.BOARD'),
    icon: 'i-lucide-columns-3',
    isSelected: showBoard.value,
  },
]);
const onUpdated = () => {
  if (showBoard.value) board.value?.refresh();
};
const created = task => {
  onUpdated();
  router.push({ path: `${basePath.value}/${task.id}`, query: route.query });
};
onBeforeRouteLeave(() => store.dispatch('internalTasks/clearSelectedState'));
</script>

<template>
  <section
    class="flex h-full min-h-0 w-full min-w-0 flex-col overflow-hidden bg-n-surface-1"
  >
    <header
      v-if="!mobile || !selected"
      class="flex shrink-0 items-center justify-between gap-3 px-4 py-4 md:px-6"
    >
      <h1 class="m-0 text-xl font-medium text-n-slate-12">
        {{ t('INTERNAL_TASKS.INBOX.TITLE') }}
      </h1>
      <div class="flex items-center gap-2">
        <Button
          intent="primary"
          icon="i-lucide-plus"
          :label="t('INTERNAL_TASKS.FORM.DIALOG_TITLE')"
          @click="form.open()"
        />
      </div>
    </header>
    <div class="flex min-h-0 min-w-0 flex-1">
      <main
        v-if="!mobile || !selected"
        class="flex min-h-0 min-w-0 flex-1 flex-col px-4 pb-4 md:px-6"
      >
        <TaskList
          :task-id="taskId"
          :board-mode="showBoard"
          @create="form.open()"
          @updated="onUpdated"
        >
          <template #toolbar>
            <TabBar
              class="ms-auto shrink-0"
              size="md"
              :tabs="viewItems"
              :initial-active-tab="showBoard ? 1 : 0"
              :group-label="t('INTERNAL_TASKS.LIST.VIEW')"
              @tab-changed="showBoard = $event.action === 'board'"
            />
          </template>
          <template v-if="showBoard" #board="{ params }">
            <TaskKanban ref="board" :task-id="taskId" :filters="params" />
          </template>
        </TaskList>
      </main>
      <TaskDetail
        v-if="selected"
        :task-id="taskId"
        :is-on-expanded-layout="mobile"
        @updated="onUpdated"
        @close="router.push({ path: basePath, query: route.query })"
      />
    </div>
    <ConversationTaskForm ref="form" @created="created" />
  </section>
</template>
