<script setup>
import { computed, getCurrentInstance, ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { useDebounceFn } from '@vueuse/core';
import { useStore, useMapGetter } from 'dashboard/composables/store';
import { useAbortableRequest } from 'dashboard/composables/useAbortableRequest';
import { useAlert } from 'dashboard/composables';
import InternalTasksAPI from 'dashboard/api/internalTasks';
import ContactsAPI from 'dashboard/api/contacts';
import Dialog from 'next/dialog/Dialog.vue';
import Input from 'next/input/Input.vue';
import Button from 'next/button/Button.vue';
import Avatar from 'next/avatar/Avatar.vue';
import TabBar from 'next/tabbar/TabBar.vue';
import ComboBox from 'next/combobox/ComboBox.vue';
import MenuPopover from 'next/dropdown-menu/MenuPopover.vue';
import MessagePreview from 'dashboard/components/widgets/conversation/MessagePreview.vue';
import TaskAssignmentPicker from './TaskAssignmentPicker.vue';
import TaskDueFields from './TaskDueFields.vue';

const props = defineProps({
  conversationId: { type: [String, Number], default: null },
});
const emit = defineEmits(['created']);
const { t } = useI18n();
const noteId = `task-create-note-${getCurrentInstance().uid}`;
const clientId = `task-create-client-${getCurrentInstance().uid}`;
const store = useStore();
const currentUser = useMapGetter('getCurrentUser');
const templates = useMapGetter('internalTasks/getTaskTemplates');
const timezone = useMapGetter('internalTasks/getTimezone');
const uiFlags = useMapGetter('internalTasks/getUIFlags');
const dialog = ref(null);
const title = ref('');
const description = ref('');
const dueAt = ref(null);
const validDate = ref(true);
const priority = ref('normal');
const contactId = ref(null);
const contacts = ref([]);
const contactSearchError = ref(false);
const context = ref(null);
const contextError = ref('');
const activeConversationId = ref(null);
const sourceMessageId = ref(null);
const anchorMessage = ref(null);
const selectedTemplateId = ref(null);
const metadata = ref({});
const assignment = ref({ assignedToId: null, teamId: null });
const requestId = ref('');
const contextRequest = useAbortableRequest();
const contactsRequest = useAbortableRequest();
const priorities = ['normal', 'high', 'urgent'];
const defaultTemplateTitles = {
  verify_payment: 'Verify payment',
  issue_invoice: 'Issue invoice',
  prepare_order: 'Prepare order',
  ship_order: 'Ship order',
  call_customer: 'Call customer',
};
const defaultMetadataLabels = {
  payment_reference: 'Payment reference',
  invoice_number: 'Invoice number',
  tracking_number: 'Tracking number',
  carrier: 'Carrier',
};
const templateTitle = template =>
  defaultTemplateTitles[template.key] === template.title
    ? t(`INTERNAL_TASKS.TEMPLATES.${template.key}`)
    : template.title;
const priorityTabs = computed(() =>
  priorities.map(key => ({
    label: t(`INTERNAL_TASKS.PRIORITY.${key.toUpperCase()}`),
  }))
);
const contactOptions = computed(() =>
  contacts.value.map(contact => ({
    value: contact.id,
    label: contact.name,
    thumbnail: {
      name: contact.name,
      src: contact.thumbnail,
      roundedFull: true,
    },
  }))
);
const selectedContact = computed(() =>
  contacts.value.find(contact => contact.id === contactId.value)
);
const selectedTemplate = computed(() =>
  templates.value.find(item => item.id === selectedTemplateId.value)
);
const metadataLabel = field =>
  selectedTemplate.value.title ===
    defaultTemplateTitles[selectedTemplate.value.key] &&
  field.label === defaultMetadataLabels[field.key]
    ? t(`INTERNAL_TASKS.TEMPLATE_FIELDS.${field.key}`)
    : field.label;
const metadataFields = computed(
  () => selectedTemplate.value?.metadataSchema || []
);
const templateItems = computed(() =>
  templates.value.map(item => ({
    action: 'template',
    value: item.id,
    label: templateTitle(item),
  }))
);
const canSubmit = computed(
  () =>
    title.value.trim() &&
    context.value &&
    validDate.value &&
    !contextError.value &&
    !contextRequest.isPending.value
);

const loadContacts = async (query = '') => {
  try {
    contactSearchError.value = false;
    const response = await contactsRequest.run(signal =>
      query.trim()
        ? ContactsAPI.search(query, 1, 'name', '', { signal })
        : ContactsAPI.get(1, 'name', '', 25)
    );
    if (response) contacts.value = response.data.payload;
  } catch {
    contactSearchError.value = true;
  }
};
const searchContacts = useDebounceFn(loadContacts, 250);
const loadContext = async () => {
  context.value = null;
  contextError.value = '';
  if (!activeConversationId.value && !contactId.value) return;
  try {
    const params = activeConversationId.value
      ? { conversation_id: activeConversationId.value }
      : { contact_id: contactId.value };
    const response = await contextRequest.run(signal =>
      InternalTasksAPI.getContext(params, { signal })
    );
    if (!response) return;
    context.value = response.data;
    contactId.value = response.data.contact.id;
    contacts.value = [
      response.data.contact,
      ...contacts.value.filter(item => item.id !== response.data.contact.id),
    ];
    assignment.value = {
      assignedToId: response.data.agents.some(
        agent => agent.id === currentUser.value.id
      )
        ? currentUser.value.id
        : null,
      teamId: null,
    };
  } catch (error) {
    contextError.value =
      error.response?.data?.message || t('INTERNAL_TASKS.ERRORS.CONTEXT');
  }
};
watch(contactId, () => {
  if (!activeConversationId.value) loadContext();
});

const open = async ({
  conversationId,
  sourceMessageId: messageId,
  anchorMessage: message,
} = {}) => {
  activeConversationId.value = conversationId || props.conversationId;
  contactId.value = null;
  title.value = '';
  description.value = '';
  dueAt.value = null;
  validDate.value = true;
  priority.value = 'normal';
  selectedTemplateId.value = null;
  metadata.value = {};
  context.value = null;
  contextError.value = '';
  sourceMessageId.value = messageId || null;
  anchorMessage.value = message || null;
  requestId.value = crypto.randomUUID();
  dialog.value.open();
  store.dispatch('internalTasks/fetchTabCounts');
  store.dispatch('internalTasks/fetchTaskTemplates');
  if (activeConversationId.value) await loadContext();
  else await loadContacts();
};
const selectTemplate = item => {
  selectedTemplateId.value = item.value;
  const template = selectedTemplate.value;
  title.value = templateTitle(template);
  priority.value = template.defaultPriority;
  metadata.value = {};
  if (
    template.defaultTeamId &&
    context.value?.teams.some(team => team.id === template.defaultTeamId)
  ) {
    assignment.value = { assignedToId: null, teamId: template.defaultTeamId };
  }
};
const submit = async () => {
  if (!canSubmit.value || uiFlags.value.isCreating) return;
  const payload = {
    title: title.value,
    description: description.value,
    due_at: dueAt.value,
    priority: priority.value,
    task_template_id: selectedTemplateId.value,
    assigned_to_id: assignment.value.assignedToId,
    team_id: assignment.value.teamId,
    metadata: metadata.value,
    request_id: requestId.value,
    ...(sourceMessageId.value
      ? { source_message_id: sourceMessageId.value }
      : {}),
  };
  try {
    const task = await store.dispatch('internalTasks/createConversationTask', {
      conversationId: activeConversationId.value,
      contactId: contactId.value,
      payload,
    });
    dialog.value.close();
    emit('created', task);
  } catch (error) {
    useAlert(
      error.response?.data?.message ||
        error.response?.data?.errors?.join(', ') ||
        t('INTERNAL_TASKS.ERRORS.SAVE')
    );
  }
};
defineExpose({ open });
</script>

<template>
  <Dialog
    ref="dialog"
    width="lg"
    compact
    body-scroll
    :title="t('INTERNAL_TASKS.FORM.DIALOG_TITLE')"
    :show-confirm-button="false"
    :show-cancel-button="false"
    :is-loading="uiFlags.isCreating"
    @confirm="submit"
    @close="
      contextRequest.abort();
      contactsRequest.abort();
    "
  >
    <div class="flex flex-col gap-3">
      <div class="flex flex-col gap-1.5">
        <Input
          v-model="title"
          class="!gap-1.5"
          :label="t('INTERNAL_TASKS.FORM.TITLE')"
          autofocus
          required
        />
        <MenuPopover
          v-if="templates.length"
          chat-menu
          :menu-items="templateItems"
          :label="t('INTERNAL_TASKS.FORM.TEMPLATE')"
          @action="selectTemplate"
        >
          <template #trigger="{ toggle }">
            <Button
              type="button"
              intent="link"
              size="xs"
              :label="t('INTERNAL_TASKS.FORM.TEMPLATE')"
              @click="toggle"
            />
          </template>
        </MenuPopover>
        <div
          v-if="metadataFields.length"
          class="flex flex-col gap-3 border-0 border-s-2 border-solid border-n-weak ps-3"
        >
          <Input
            v-for="field in metadataFields"
            :key="field.key"
            v-model="metadata[field.key]"
            class="!gap-1.5"
            :label="metadataLabel(field)"
          />
        </div>
      </div>
      <div>
        <ComboBox
          :id="clientId"
          v-model="contactId"
          has-thumbnail
          :label="t('INTERNAL_TASKS.FORM.CLIENT')"
          :options="contactOptions"
          :disabled="Boolean(activeConversationId)"
          :allow-deselect="false"
          :loading="contactsRequest.isPending.value"
          :search-error="contactSearchError"
          :aria-label="t('INTERNAL_TASKS.FORM.CLIENT')"
          :placeholder="t('INTERNAL_TASKS.FORM.CLIENT')"
          show-search
          use-api-results
          teleport
          @search="searchContacts"
          @open="loadContacts()"
        >
          <template #trigger="{ toggle, open: isOpen }">
            <Button
              :id="clientId"
              type="button"
              intent="secondary"
              class="w-full justify-between !px-3"
              :disabled="Boolean(activeConversationId)"
              :aria-label="t('INTERNAL_TASKS.FORM.CLIENT')"
              :aria-expanded="isOpen"
              aria-haspopup="listbox"
              @click="toggle"
              @keydown.down.prevent="!isOpen && toggle()"
            >
              <Avatar
                v-if="selectedContact"
                :name="selectedContact.name"
                :src="selectedContact.thumbnail"
                :size="20"
                rounded-full
              />
              <span class="min-w-0 flex-1 truncate text-start">
                {{ selectedContact?.name || t('INTERNAL_TASKS.FORM.CLIENT') }}
              </span>
              <span
                class="i-lucide-chevron-down size-3 shrink-0 text-n-slate-11"
                aria-hidden="true"
              />
            </Button>
          </template>
        </ComboBox>
        <p v-if="contextError" role="alert" class="m-0 text-xs text-n-ruby-11">
          {{ contextError }}
        </p>
      </div>
      <div class="flex flex-col gap-1.5">
        <label class="m-0 text-heading-3 text-n-slate-12">{{
          t('INTERNAL_TASKS.FORM.RESPONSIBLE')
        }}</label>
        <TaskAssignmentPicker
          v-model="assignment"
          field
          :agents="context?.agents || []"
          :teams="context?.teams || []"
          :disabled="!context || contextRequest.isPending.value"
        />
      </div>
      <TaskDueFields
        v-model="dueAt"
        :timezone="timezone"
        @validity="validDate = $event"
      />
      <div class="flex flex-col gap-1.5">
        <label class="m-0 text-heading-3 text-n-slate-12">{{
          t('INTERNAL_TASKS.FORM.PRIORITY')
        }}</label>
        <TabBar
          :tabs="priorityTabs"
          :initial-active-tab="priorities.indexOf(priority)"
          :group-label="t('INTERNAL_TASKS.FORM.PRIORITY')"
          size="md"
          @tab-changed="priority = priorities[priorityTabs.indexOf($event)]"
        />
      </div>
      <Input
        :id="noteId"
        v-model="description"
        class="!gap-1.5"
        :label="t('INTERNAL_TASKS.FORM.DESCRIPTION')"
        :placeholder="t('INTERNAL_TASKS.FORM.OPTIONAL')"
      />
      <MessagePreview
        v-if="anchorMessage"
        :message="anchorMessage"
        :show-message-type="false"
      />
    </div>
    <template #footer>
      <div class="flex justify-end gap-2">
        <Button
          type="button"
          intent="secondary"
          :label="t('INTERNAL_TASKS.FORM.CANCEL')"
          :disabled="uiFlags.isCreating"
          @click="dialog.close()"
        />
        <Button
          type="button"
          intent="primary"
          :label="t('INTERNAL_TASKS.FORM.CREATE')"
          :disabled="!canSubmit || uiFlags.isCreating"
          :is-loading="uiFlags.isCreating"
          @click="submit"
        />
      </div>
    </template>
  </Dialog>
</template>
