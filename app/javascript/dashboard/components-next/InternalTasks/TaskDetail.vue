<script setup>
import { computed, ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { useRoute } from 'vue-router';
import { useStore, useMapGetter } from 'dashboard/composables/store';
import { useAbortableRequest } from 'dashboard/composables/useAbortableRequest';
import { useInternalTaskActions } from 'dashboard/composables/useInternalTaskActions';
import { useAlert } from 'dashboard/composables';
import { frontendURL, conversationUrl } from 'dashboard/helper/URLHelper';
import { taskDueLabel } from 'dashboard/helper/taskDates';
import InternalTasksAPI from 'dashboard/api/internalTasks';
import Button from 'next/button/Button.vue';
import Input from 'next/input/Input.vue';
import TextArea from 'next/textarea/TextArea.vue';
import Avatar from 'next/avatar/Avatar.vue';
import MenuPopover from 'next/dropdown-menu/MenuPopover.vue';
import Spinner from 'next/spinner/Spinner.vue';
import LoadErrorNotice from 'next/LoadErrorNotice.vue';
import MessagePreview from 'dashboard/components/widgets/conversation/MessagePreview.vue';
import TaskAssignmentPicker from './TaskAssignmentPicker.vue';
import TaskStatusPicker from './TaskStatusPicker.vue';
import TaskDueFields from './TaskDueFields.vue';
import TaskActivityLog from './TaskActivityLog.vue';

const props = defineProps({
  taskId: { type: [String, Number], required: true },
  isOnExpandedLayout: { type: Boolean, default: false },
});
const emit = defineEmits(['updated', 'close']);
const store = useStore();
const route = useRoute();
const { t, locale } = useI18n();
const task = useMapGetter('internalTasks/getSelectedTask');
const timezone = useMapGetter('internalTasks/getTimezone');
const title = ref('');
const description = ref('');
const multilineDescription = computed(() => /[\r\n]/.test(description.value));
const reason = ref('');
const dueAt = ref(null);
const validDate = ref(true);
const dateOpen = ref(false);
const context = ref(null);
const loadError = ref(false);
const statusPicker = ref(null);
const contextRequest = useAbortableRequest();
const conversationId = computed(() => task.value?.conversation?.id);
const { uiFlags, isTerminal, runAction } = useInternalTaskActions(
  task,
  conversationId,
  () => emit('updated')
);
const assignment = computed(() => ({
  assignedToId: task.value?.assignedToId,
  teamId: task.value?.teamId,
}));
const priorities = computed(() =>
  ['normal', 'high', 'urgent'].map(value => ({
    action: 'priority',
    value,
    label: t(`INTERNAL_TASKS.PRIORITY.${value.toUpperCase()}`),
    isSelected: task.value?.priority === value,
  }))
);
const linkedConversation = computed(() =>
  task.value
    ? frontendURL(
        conversationUrl({
          accountId: route.params.accountId,
          id: task.value.conversation.id,
        })
      )
    : ''
);
const sourceLink = computed(() => ({
  path: linkedConversation.value,
  query: { messageId: task.value?.sourceMessageId },
}));

const load = async () => {
  loadError.value = false;
  context.value = null;
  try {
    const loaded = await store.dispatch('internalTasks/fetchTask', {
      taskId: props.taskId,
    });
    if (!loaded || String(loaded.id) !== String(props.taskId)) return;
    const response = await contextRequest.run(signal =>
      InternalTasksAPI.getContext(
        { conversation_id: loaded.conversation.id },
        { signal }
      )
    );
    if (response) context.value = response.data;
  } catch {
    loadError.value = true;
  }
};
watch(() => props.taskId, load, { immediate: true });
watch(
  task,
  value => {
    if (!value) return;
    title.value = value.title;
    description.value = value.description || '';
    reason.value = value.blockedReason || '';
    dueAt.value = value.dueAt;
  },
  { immediate: true }
);

const save = async attributes => {
  if (uiFlags.value.isUpdating || !task.value) return;
  try {
    await store.dispatch('internalTasks/updateTask', {
      taskId: task.value.id,
      conversationId: conversationId.value,
      payload: attributes,
    });
    emit('updated');
  } catch (error) {
    useAlert(
      error.response?.data?.message ||
        error.response?.data?.errors?.join(', ') ||
        t('INTERNAL_TASKS.ERRORS.SAVE')
    );
  }
};
const changeState = attributes => {
  if (attributes.status === 'completed') runAction('completeTask');
  else save(attributes);
};
const saveTitle = () => {
  if (title.value.trim() && title.value !== task.value.title)
    save({ title: title.value.trim() });
};
const saveDate = () => {
  if (!validDate.value) return;
  let value = dueAt.value;
  if (typeof value === 'number') value = new Date(value * 1000).toISOString();
  save({ due_at: value });
  dateOpen.value = false;
};
</script>

<template>
  <aside
    class="relative flex h-full min-h-0 w-full shrink-0 flex-col overflow-y-auto border-0 border-s border-solid border-n-weak bg-n-surface-1 p-3.5"
    :class="{ 'md:w-[25rem] lg:w-[27rem]': !isOnExpandedLayout }"
    :aria-label="t('INTERNAL_TASKS.INBOX.TASK_DETAIL')"
    @keydown.esc="emit('close')"
  >
    <div class="absolute end-3.5 top-3.5 z-10 flex">
      <Button
        type="button"
        intent="tertiary"
        icon="i-lucide-x"
        :aria-label="t('INTERNAL_TASKS.EDITOR.CLOSE')"
        @click="emit('close')"
      />
    </div>
    <div v-if="uiFlags.isFetchingTask && !task" class="flex justify-center p-8">
      <Spinner />
    </div>
    <LoadErrorNotice
      v-else-if="loadError || !task"
      :title="t('INTERNAL_TASKS.ERRORS.LOAD')"
      @retry="load"
    />
    <div v-else class="flex flex-col gap-3.5">
      <Input
        v-model="title"
        bare
        class="h-8 pe-10 [&>input]:!ps-0"
        custom-input-class="!text-base !font-medium"
        :aria-label="t('INTERNAL_TASKS.FORM.TITLE')"
        @blur="saveTitle"
        @enter="saveTitle"
      />
      <div v-if="!isTerminal" class="flex gap-2">
        <Button
          type="button"
          intent="primary"
          :label="t('INTERNAL_TASKS.EDITOR.COMPLETE')"
          :disabled="uiFlags.isUpdating"
          @click="runAction('completeTask')"
        />
        <Button
          v-if="task.status === 'pending'"
          type="button"
          intent="secondary"
          :label="t('INTERNAL_TASKS.ACTIONS.START')"
          :disabled="uiFlags.isUpdating"
          @click="runAction('startTask')"
        />
        <MenuPopover
          chat-menu
          :menu-items="[
            { action: 'delete', label: t('INTERNAL_TASKS.EDITOR.CANCEL') },
          ]"
          @action="statusPicker.cancel()"
        >
          <template #trigger="{ toggle }">
            <Button
              type="button"
              intent="secondary"
              icon="i-lucide-ellipsis"
              :aria-label="t('CONVERSATION.HEADER.MORE_ACTIONS')"
              @click="toggle"
            />
          </template>
        </MenuPopover>
      </div>
      <dl
        class="m-0 grid auto-rows-[2rem] grid-cols-[7rem_minmax(0,1fr)] items-center gap-x-1.5 gap-y-3 text-ctl"
      >
        <dt class="text-n-slate-11">{{ t('INTERNAL_TASKS.EDITOR.STATE') }}</dt>
        <dd class="m-0">
          <TaskStatusPicker
            ref="statusPicker"
            :task="task"
            :disabled="uiFlags.isUpdating"
            @change="changeState"
          />
        </dd>
        <dt class="text-n-slate-11">
          {{ t('INTERNAL_TASKS.EDITOR.ASSIGNEE') }}
        </dt>
        <dd class="m-0 min-w-0">
          <TaskAssignmentPicker
            :model-value="assignment"
            :agents="context?.agents || []"
            :teams="context?.teams || []"
            :disabled="uiFlags.isUpdating || !context"
            @update:model-value="
              save({
                assigned_to_id: $event.assignedToId,
                team_id: $event.teamId,
              })
            "
          />
        </dd>
        <dt class="text-n-slate-11">{{ t('INTERNAL_TASKS.EDITOR.DUE') }}</dt>
        <dd class="m-0 min-w-0">
          <MenuPopover
            v-model:open="dateOpen"
            :label="t('INTERNAL_TASKS.EDITOR.DUE')"
            panel-class="w-80 max-w-[calc(100vw-2rem)] !p-0"
            align="start"
          >
            <template #trigger="{ toggle }">
              <Button type="button" intent="tertiary" @click="toggle">
                <span>{{ taskDueLabel(task, timezone, locale, t) }}</span>
                <span
                  class="i-lucide-chevron-down size-3 text-n-slate-11"
                  aria-hidden="true"
                />
              </Button>
            </template>
            <template #content>
              <div class="flex flex-col gap-3.5 p-3.5">
                <TaskDueFields
                  v-model="dueAt"
                  :timezone="timezone"
                  @validity="validDate = $event"
                />
                <div class="flex justify-between gap-2">
                  <Button
                    type="button"
                    intent="tertiary"
                    :label="t('INTERNAL_TASKS.EDITOR.NO_DATE')"
                    @click="
                      dueAt = null;
                      saveDate();
                    "
                  /><Button
                    type="button"
                    intent="primary"
                    :label="t('INTERNAL_TASKS.EDITOR.SAVE')"
                    :disabled="!validDate || uiFlags.isUpdating"
                    @click="saveDate"
                  />
                </div>
              </div>
            </template>
          </MenuPopover>
        </dd>
        <dt class="text-n-slate-11">
          {{ t('INTERNAL_TASKS.EDITOR.PRIORITY') }}
        </dt>
        <dd class="m-0">
          <MenuPopover
            chat-menu
            :menu-items="priorities"
            :label="t('INTERNAL_TASKS.EDITOR.PRIORITY')"
            align="start"
            @action="save({ priority: $event.value })"
          >
            <template #trigger="{ toggle }">
              <Button type="button" intent="tertiary" @click="toggle">
                <span>{{
                  t(`INTERNAL_TASKS.PRIORITY.${task.priority.toUpperCase()}`)
                }}</span>
                <span
                  class="i-lucide-chevron-down size-3 text-n-slate-11"
                  aria-hidden="true"
                />
              </Button>
            </template>
          </MenuPopover>
        </dd>
        <dt class="text-n-slate-11">{{ t('INTERNAL_TASKS.EDITOR.CLIENT') }}</dt>
        <dd class="m-0 flex h-8 min-w-0 items-center gap-2 px-3">
          <Avatar
            :name="task.conversation.contactName"
            :src="task.conversation.thumbnail"
            :size="20"
            rounded-full
          /><span class="truncate text-n-slate-12">{{
            task.conversation.contactName
          }}</span>
        </dd>
      </dl>
      <div
        v-if="task.status === 'blocked'"
        class="border-0 border-s-2 border-solid border-n-weak ps-3"
      >
        <Input
          v-model="reason"
          :label="t('INTERNAL_TASKS.EDITOR.BLOCKED_REASON')"
          @blur="
            reason !== task.blockedReason && save({ blocked_reason: reason })
          "
          @enter="save({ blocked_reason: reason })"
        />
      </div>
      <router-link :to="linkedConversation" class="ui-link w-fit text-ctl">
        {{ t('INTERNAL_TASKS.INBOX.OPEN_CONVERSATION') }}
      </router-link>
      <router-link
        v-if="task.sourceMessage"
        :to="sourceLink"
        class="rounded-lg bg-n-slate-2 px-3 py-2 text-ctl text-n-slate-11"
      >
        <MessagePreview
          :message="task.sourceMessage"
          :show-message-type="false"
        />
      </router-link>
      <section v-if="task.description" class="flex flex-col gap-1.5">
        <h3 class="m-0 text-sm font-medium text-n-slate-12">
          {{ t('INTERNAL_TASKS.EDITOR.DESCRIPTION') }}
        </h3>
        <TextArea
          v-if="multilineDescription"
          :id="`task-description-${task.id}`"
          v-model="description"
          :aria-label="t('INTERNAL_TASKS.EDITOR.DESCRIPTION')"
          @blur="description !== task.description && save({ description })"
        />
        <Input
          v-else
          v-model="description"
          :aria-label="t('INTERNAL_TASKS.EDITOR.DESCRIPTION')"
          @blur="description !== task.description && save({ description })"
          @enter="description !== task.description && save({ description })"
        />
      </section>
      <TaskActivityLog
        :events="task.events || []"
        :task-id="task.id"
        :conversation-id="conversationId"
      />
    </div>
  </aside>
</template>
