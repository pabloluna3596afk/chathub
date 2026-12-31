<script setup>
import { computed, ref, watch } from 'vue';
import { useStore, useMapGetter } from 'dashboard/composables/store';
import Button from 'dashboard/components-next/button/Button.vue';
import Spinner from 'dashboard/components-next/spinner/Spinner.vue';
import ConversationTaskForm from './ConversationTaskForm.vue';
import ConversationTaskItem from './ConversationTaskItem.vue';
import camelcaseKeys from 'camelcase-keys';
import InternalTasksAPI from 'dashboard/api/internalTasks';
import { useAbortableRequest } from 'dashboard/composables/useAbortableRequest';
import LoadErrorNotice from 'next/LoadErrorNotice.vue';

const props = defineProps({
  conversationId: { type: [String, Number], default: null },
  contactId: { type: [String, Number], default: null },
  hideCreateButton: { type: Boolean, default: false },
});

const store = useStore();
const uiFlags = useMapGetter('internalTasks/getUIFlags');
const formRef = ref(null);
const hasError = ref(false);
const contactTasks = ref([]);
const total = ref(0);
const page = ref(1);
const request = useAbortableRequest();
const isLoading = computed(() =>
  props.contactId ? request.isPending.value : uiFlags.value.isFetchingList
);

const tasks = computed(() =>
  props.contactId
    ? contactTasks.value
    : store.getters['internalTasks/getConversationTasks'](props.conversationId)
);

const fetchTasks = async (nextPage = 1) => {
  hasError.value = false;
  try {
    if (props.contactId) {
      const response = await request.run(signal =>
        InternalTasksAPI.getTasks(
          { contact_id: props.contactId, page: nextPage },
          { signal }
        )
      );
      if (!response) return;
      const records = camelcaseKeys(response.data, { deep: true });
      contactTasks.value =
        nextPage === 1 ? records : [...contactTasks.value, ...records];
      total.value = Number(response.headers['x-total-count']);
      page.value = nextPage;
      return;
    }
    await store.dispatch('internalTasks/fetchConversationTasks', {
      conversationId: props.conversationId,
    });
  } catch {
    hasError.value = true;
  }
};

const openForm = () => formRef.value?.open();

watch(
  () => props.contactId || props.conversationId,
  () => {
    contactTasks.value = [];
    total.value = 0;
    fetchTasks();
  },
  { immediate: true }
);
defineExpose({ openForm });
</script>

<template>
  <div>
    <div class="mb-2 flex flex-wrap items-center justify-between gap-2">
      <h4 v-if="contactId" class="text-sm font-medium text-n-slate-12">
        {{ $t('CONTACTS_LAYOUT.DETAILS.TASKS') }}
        <span
          v-if="!hasError && !isLoading"
          class="ms-1 text-xs font-normal text-n-slate-11"
          >{{ total }}</span
        >
      </h4>
      <div v-if="!hideCreateButton && (!contactId || conversationId)">
        <Button
          intent="link"
          size="xs"
          icon="i-lucide-plus"
          :label="$t('INTERNAL_TASKS.PANEL.NEW')"
          @click="openForm"
        />
      </div>
    </div>

    <LoadErrorNotice
      v-if="hasError"
      :title="$t('INTERNAL_TASKS.ERRORS.LOAD')"
      compact
      @retry="fetchTasks()"
    />
    <div v-else-if="isLoading" class="flex justify-center py-8">
      <Spinner />
    </div>

    <div v-else-if="!tasks.length" class="py-1 text-ctl text-n-slate-11">
      <p class="text-sm text-n-slate-11">
        {{
          contactId
            ? $t('CONTACTS_LAYOUT.DETAILS.NO_TASKS')
            : $t('INTERNAL_TASKS.PANEL.EMPTY')
        }}
      </p>
    </div>

    <div
      v-else
      v-overlay-scrollbar
      class="flex max-h-[20rem] flex-col overflow-y-auto pb-1"
    >
      <ConversationTaskItem
        v-for="task in tasks"
        :key="task.id"
        :task="task"
        :conversation-id="task.conversation?.id || conversationId"
        @updated="fetchTasks()"
      />
    </div>

    <Button
      v-if="contactId && contactTasks.length < total && !hasError"
      intent="link"
      size="sm"
      :label="$t('CONTACTS_LAYOUT.LOAD_MORE')"
      @click="fetchTasks(page + 1)"
    />
    <p v-if="contactId && !conversationId" class="mt-2 text-xs text-n-slate-11">
      {{ $t('CONTACTS_LAYOUT.DETAILS.NO_CONVERSATION') }}
    </p>
    <ConversationTaskForm
      ref="formRef"
      :conversation-id="conversationId"
      @created="fetchTasks()"
    />
  </div>
</template>
