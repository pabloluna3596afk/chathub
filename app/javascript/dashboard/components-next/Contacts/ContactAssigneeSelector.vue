<script setup>
import { computed, ref, watch } from 'vue';
import { useStore } from 'vuex';
import { useFunctionGetter } from 'dashboard/composables/store';
import { useContactOwner } from 'dashboard/composables/useContactOwner';
import { useAdmin } from 'dashboard/composables/useAdmin';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';
import { CHAT_ACTION_TOOLTIP_CLASS } from 'dashboard/helper/chatActionTooltip';
import { useI18n } from 'vue-i18n';
import { useAlert } from 'dashboard/composables';
import OutlinedSelectField from 'dashboard/components-next/CustomAttributes/OutlinedSelectField.vue';
import OutlinedAttributeField from 'dashboard/components-next/CustomAttributes/OutlinedAttributeField.vue';
import NextButton from 'dashboard/components-next/button/Button.vue';

const props = defineProps({
  contact: {
    type: Object,
    required: true,
  },
  disabled: {
    type: Boolean,
    default: false,
  },
  row: {
    type: Boolean,
    default: false,
  },
});

const emit = defineEmits(['update']);

const { t } = useI18n();
const store = useStore();
const { contactOwnerEnabled } = useContactOwner();
const { isAdmin } = useAdmin();
const removeDialog = ref(null);

const isUpdating = ref(false);

const currentUser = computed(() => store.getters.getCurrentUser);
const currentUserId = computed(() => currentUser.value?.id);

const agents = computed(() => store.getters['agents/getAgents'] || []);

const contactId = computed(() => props.contact?.id);
const resolvedContact = useFunctionGetter('contacts/getContactById', contactId);

const assignedAgentId = computed(
  () =>
    resolvedContact.value?.assignedAgentId ??
    resolvedContact.value?.assigned_agent_id
);
const assignedAgent = computed(
  () =>
    resolvedContact.value?.assignedAgent ??
    resolvedContact.value?.assigned_agent
);

const isAssignedToMe = computed(
  () =>
    assignedAgentId.value &&
    Number(assignedAgentId.value) === Number(currentUserId.value)
);

const isUnassigned = computed(() => !assignedAgentId.value);

const assignedAgentName = computed(
  () => assignedAgent.value?.name || assignedAgent.value?.available_name || ''
);

const selectedAgent = computed(() => {
  if (!assignedAgentId.value) return null;
  return (
    agents.value.find(agent => agent.id === Number(assignedAgentId.value)) ||
    assignedAgent.value ||
    null
  );
});

const agentsList = computed(() => {
  const noneOption = {
    id: 0,
    name: t('CONTACTS_LAYOUT.DETAILS.ASSIGNEE.NONE') || 'None',
    role: 'agent',
    account_id: 0,
    email: '',
    confirmed: true,
  };
  return [noneOption, ...agents.value];
});

const fetchAgents = () => {
  store.dispatch('agents/get');
};

watch(
  [() => store.getters.getCurrentAccountId, contactOwnerEnabled, isAdmin],
  ([, enabled, admin]) => {
    if (enabled && admin) fetchAgents();
  },
  { immediate: true }
);

const updateAssignedAgent = async agentId => {
  if (isUpdating.value || !contactOwnerEnabled.value) return;

  isUpdating.value = true;
  try {
    await store.dispatch('contacts/update', {
      id: props.contact.id,
      assignedAgentId: agentId,
    });
    emit('update', { assignedAgentId: agentId });
    useAlert(t('CONTACTS_LAYOUT.DETAILS.ASSIGNEE.UPDATE_SUCCESS'));
  } catch {
    useAlert(t('CONTACTS_LAYOUT.DETAILS.ASSIGNEE.UPDATE_ERROR'));
  } finally {
    isUpdating.value = false;
  }
};

const handleSelect = async agent => {
  if (!isAdmin.value) return;

  const selectedAgentId = agent?.id ? Number(agent.id) : null;
  // Treat id 0 as unassign
  const nextId = selectedAgentId === 0 ? null : selectedAgentId;
  if (nextId === (assignedAgentId.value || null)) return;

  if (nextId === null) removeDialog.value?.open();
  else await updateAssignedAgent(nextId);
};

const handleSelfAssign = () => {
  if (!currentUserId.value) return;
  updateAssignedAgent(currentUserId.value);
};

const handleSelfUnassign = () => {
  removeDialog.value?.open();
};
</script>

<template>
  <!-- Admin: outlined select (DropdownMenu) -->
  <OutlinedSelectField
    v-if="contactOwnerEnabled && isAdmin"
    :label="
      row
        ? t('CONTACTS_LAYOUT.DETAILS.ASSIGNEE.ROW_LABEL')
        : t('CONTACTS_LAYOUT.DETAILS.ASSIGNEE.LABEL')
    "
    :options="agentsList"
    :selected-item="selectedAgent"
    :placeholder="t('CONTACTS_LAYOUT.DETAILS.ASSIGNEE.NONE')"
    :disabled="disabled || isUpdating"
    has-thumbnail
    :row="row"
    :class="{
      // No animate-pulse: opacity animation traps the dropdown stacking
      // context and makes the menu look transparent over sidebar content.
      'ring-2 ring-n-brand/70 rounded-lg': isUnassigned && !row,
    }"
    @select="handleSelect"
  />

  <!-- Agent: self-assign / view -->
  <component
    :is="row ? 'div' : OutlinedAttributeField"
    v-else-if="contactOwnerEnabled"
    v-bind="
      row
        ? {}
        : { label: t('CONTACTS_LAYOUT.DETAILS.ASSIGNEE.LABEL'), filled: true }
    "
    :class="
      row
        ? 'grid min-w-0 grid-cols-[6rem_minmax(0,1fr)] items-center gap-2'
        : { 'ring-2 ring-n-brand/70 rounded-lg': isUnassigned }
    "
  >
    <span v-if="row" class="text-xs text-n-slate-10">
      {{ t('CONTACTS_LAYOUT.DETAILS.ASSIGNEE.ROW_LABEL') }}
    </span>
    <NextButton
      v-if="isUnassigned"
      class="w-full !h-8 !outline-none !shadow-none !bg-transparent"
      size="sm"
      slate
      ghost
      :is-loading="isUpdating"
      :disabled="disabled || isUpdating || !currentUserId"
      :label="t('CONTACTS_LAYOUT.DETAILS.ASSIGNEE.SELF_ASSIGN')"
      @click="handleSelfAssign"
    />

    <div
      v-else-if="isAssignedToMe"
      class="flex items-center gap-1 min-h-8 w-full"
    >
      <span
        class="flex-1 min-w-0 text-sm text-n-slate-12 truncate"
        :title="assignedAgentName"
      >
        {{ assignedAgentName }}
      </span>
      <NextButton
        v-tooltip.left="{
          content: t('CONTACTS_LAYOUT.DETAILS.ASSIGNEE.SELF_UNASSIGN'),
          popperClass: CHAT_ACTION_TOOLTIP_CLASS,
        }"
        :aria-label="t('CONTACTS_LAYOUT.DETAILS.ASSIGNEE.SELF_UNASSIGN')"
        icon="i-lucide-user-round-x"
        ghost
        slate
        xs
        :is-loading="isUpdating"
        :disabled="disabled || isUpdating"
        @click="handleSelfUnassign"
      />
    </div>

    <div v-else class="flex items-center min-h-8 w-full">
      <span class="text-sm text-n-slate-11 truncate">
        {{
          t('CONTACTS_LAYOUT.DETAILS.ASSIGNEE.ASSIGNED_TO_OTHER', {
            agentName: assignedAgentName,
          })
        }}
      </span>
    </div>
  </component>
  <Dialog
    v-if="contactOwnerEnabled"
    ref="removeDialog"
    type="alert"
    :title="t('CONTACT_OWNER.REMOVE_TITLE')"
    :description="t('CONTACT_OWNER.REMOVE_DESCRIPTION')"
    :confirm-button-label="t('CONTACT_OWNER.REMOVE')"
    :is-loading="isUpdating"
    @confirm="updateAssignedAgent(null).then(() => removeDialog?.close())"
  />
</template>
