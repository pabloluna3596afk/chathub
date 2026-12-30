<script setup>
import { computed, onMounted, ref, watch } from 'vue';
import { useStore, useMapGetter } from 'dashboard/composables/store';
import Button from 'dashboard/components-next/button/Button.vue';
import Spinner from 'dashboard/components-next/spinner/Spinner.vue';
import ConversationTaskForm from './ConversationTaskForm.vue';
import ConversationTaskItem from './ConversationTaskItem.vue';
import LoadErrorNotice from 'next/LoadErrorNotice.vue';

const props = defineProps({
  conversationId: { type: [String, Number], required: true },
  hideCreateButton: { type: Boolean, default: false },
});

const store = useStore();
const uiFlags = useMapGetter('internalTasks/getUIFlags');
const formRef = ref(null);
const hasError = ref(false);

const tasks = computed(() =>
  store.getters['internalTasks/getConversationTasks'](props.conversationId)
);

const fetchTasks = async () => {
  hasError.value = false;
  try {
    await store.dispatch('internalTasks/fetchConversationTasks', {
      conversationId: props.conversationId,
    });
  } catch {
    hasError.value = true;
  }
};

const openForm = () => formRef.value?.open();

watch(() => props.conversationId, fetchTasks, { immediate: true });

onMounted(() => {
  store.dispatch('internalTasks/fetchTaskTemplates');
  store.dispatch('internalTasks/fetchTabCounts');
});
defineExpose({ openForm });
</script>

<template>
  <div>
    <div v-if="!hideCreateButton" class="flex justify-end px-2 py-1">
      <Button
        intent="link"
        size="xs"
        icon="i-lucide-plus"
        :label="$t('INTERNAL_TASKS.PANEL.NEW')"
        class="ml-auto"
        @click="openForm"
      />
    </div>

    <LoadErrorNotice
      v-if="hasError"
      :title="$t('INTERNAL_TASKS.ERRORS.LOAD')"
      compact
      @retry="fetchTasks"
    />
    <div v-else-if="uiFlags.isFetchingList" class="flex justify-center py-8">
      <Spinner />
    </div>

    <div v-else-if="!tasks.length" class="px-2 py-3 text-ctl text-n-slate-11">
      <p class="text-sm text-n-slate-11">
        {{ $t('INTERNAL_TASKS.PANEL.EMPTY') }}
      </p>
    </div>

    <div
      v-else
      v-overlay-scrollbar
      class="flex max-h-[20rem] flex-col overflow-y-auto px-2 pb-1"
    >
      <ConversationTaskItem
        v-for="task in tasks"
        :key="task.id"
        :task="task"
        :conversation-id="conversationId"
        @updated="fetchTasks"
      />
    </div>

    <ConversationTaskForm
      ref="formRef"
      :conversation-id="conversationId"
      @created="fetchTasks"
    />
  </div>
</template>
