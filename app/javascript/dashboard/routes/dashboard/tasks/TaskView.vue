<script setup>
import { computed, ref } from 'vue';
import { useRoute, useRouter, onBeforeRouteLeave } from 'vue-router';
import { useWindowSize } from '@vueuse/core';
import { useI18n } from 'vue-i18n';
import { useStore } from 'dashboard/composables/store';
import { frontendURL, taskListPageURL } from 'dashboard/helper/URLHelper';
import Button from 'next/button/Button.vue';
import MenuPopover from 'next/dropdown-menu/MenuPopover.vue';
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
const showBoard = ref(false);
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
  router.push(`${basePath.value}/${task.id}`);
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
        <MenuPopover
          chat-menu
          :menu-items="viewItems"
          @action="showBoard = $event.action === 'board'"
        >
          <template #trigger="{ toggle }">
            <Button
              intent="secondary"
              :label="
                t(
                  showBoard
                    ? 'INTERNAL_TASKS.LIST.BOARD'
                    : 'INTERNAL_TASKS.LIST.LIST'
                )
              "
              :icon="showBoard ? 'i-lucide-columns-3' : 'i-lucide-list'"
              @click="toggle"
            />
          </template>
        </MenuPopover>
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
        <TaskKanban
          v-if="showBoard"
          ref="board"
          :task-id="taskId"
          :is-visible="showBoard"
          :is-on-expanded-layout="mobile"
        />
        <TaskList
          v-else
          :task-id="taskId"
          @create="form.open()"
          @updated="onUpdated"
        />
      </main>
      <TaskDetail
        v-if="selected"
        :task-id="taskId"
        :is-on-expanded-layout="mobile"
        @updated="onUpdated"
        @close="router.push(basePath)"
      />
    </div>
    <ConversationTaskForm ref="form" @created="created" />
  </section>
</template>
