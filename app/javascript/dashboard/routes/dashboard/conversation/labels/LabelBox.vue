<script setup>
import { computed, nextTick, ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { useAlert } from 'dashboard/composables';
import { useMapGetter, useStore } from 'dashboard/composables/store';
import { useAdmin } from 'dashboard/composables/useAdmin';
import { useConversationLabels } from 'dashboard/composables/useConversationLabels';
import { useKeyboardEvents } from 'dashboard/composables/useKeyboardEvents';
import Spinner from 'shared/components/Spinner.vue';
import LabelDropdown from 'shared/components/ui/label/LabelDropdown.vue';
import AddLabel from 'shared/components/ui/dropdown/AddLabel.vue';
import AddLabelModal from 'dashboard/routes/dashboard/settings/labels/AddLabel.vue';
import LabelSuggestionSlot from 'dashboard/components-next/Conversation/LabelSuggestionSlot.vue';
import { useLabelNavigation } from 'dashboard/composables/useLabelNavigation';

const props = defineProps({
  contactId: { type: [Number, String], default: null },
});
const store = useStore();
const { t } = useI18n();
const isContact = computed(() => props.contactId !== null);
const { isAdmin } = useAdmin();
const {
  savedLabels: conversationLabels,
  accountLabels,
  addLabelToConversation,
  removeLabelFromConversation,
} = useConversationLabels();
const currentChat = useMapGetter('getSelectedChat');
const conversationUiFlags = useMapGetter('conversationLabels/getUIFlags');
const contactUiFlags = useMapGetter('contactLabels/getUIFlags');
const uiFlags = computed(() =>
  isContact.value ? contactUiFlags.value : conversationUiFlags.value
);
const savedLabels = computed(() =>
  isContact.value
    ? store.getters['contactLabels/getContactLabels'](props.contactId)
    : conversationLabels.value
);
const activeLabels = computed(() =>
  accountLabels.value.filter(label => savedLabels.value.includes(label.title))
);
const updateContactLabels = async labels => {
  try {
    await store.dispatch('contactLabels/update', {
      contactId: props.contactId,
      labels,
    });
  } catch {
    useAlert(t('CONTACT_PANEL.ERROR_MESSAGE'));
  }
};
const addLabel = label =>
  isContact.value
    ? updateContactLabels([...savedLabels.value, label.title])
    : addLabelToConversation(label);
const removeLabel = title =>
  isContact.value
    ? updateContactLabels(savedLabels.value.filter(label => label !== title))
    : removeLabelFromConversation(title);
watch(
  () => props.contactId,
  contactId => {
    if (contactId !== null) store.dispatch('contactLabels/get', contactId);
  },
  { immediate: true }
);
const { goToLabel } = useLabelNavigation();
const showSearchDropdownLabel = ref(false);
const createModalVisible = ref(false);
const prefillTitle = ref('');
const labelTrigger = ref(null);
const toggleLabels = () => {
  showSearchDropdownLabel.value = !showSearchDropdownLabel.value;
};
const closeDropdownLabel = () => {
  showSearchDropdownLabel.value = false;
};
const createLabel = title => {
  prefillTitle.value = title;
  closeDropdownLabel();
  createModalVisible.value = true;
};
const hideCreateModal = async () => {
  createModalVisible.value = false;
  await nextTick();
  labelTrigger.value?.querySelector('button')?.focus();
};
useKeyboardEvents({
  KeyL: {
    action: event => {
      if (isContact.value || createModalVisible.value) return;
      event.preventDefault();
      toggleLabels();
    },
  },
  Escape: { action: closeDropdownLabel, allowOnFocusedInput: true },
});
</script>

<template>
  <div class="sidebar-labels-wrap">
    <div v-if="!uiFlags.isFetching" class="w-full">
      <div
        ref="labelTrigger"
        v-on-clickaway="closeDropdownLabel"
        class="relative flex flex-wrap leading-6"
        @keyup.esc="closeDropdownLabel"
      >
        <AddLabel @add="toggleLabels" />
        <!-- Before the labels, with their margins: the accepted one lands exactly where the proposal was. -->
        <LabelSuggestionSlot
          v-if="!isContact"
          :chat="currentChat"
          size="details"
          class="mb-1 me-1 max-w-[calc(100%-0.5rem)]"
        />
        <woot-label
          v-for="label in activeLabels"
          :key="label.id"
          :title="label.title"
          :description="label.description"
          show-close
          :color="label.color"
          variant="smooth"
          title-class="!text-sm !leading-4 !px-1 !py-0"
          class="max-w-[calc(100%-0.5rem)]"
          :selectable="!isContact"
          @remove="removeLabel"
          @select="!isContact && goToLabel(label.title)"
        />

        <div
          :class="{
            'block visible': showSearchDropdownLabel,
            'hidden invisible': !showSearchDropdownLabel,
          }"
          class="border rounded-lg bg-n-alpha-3 top-6 backdrop-blur-[100px] absolute w-full shadow-lg border-n-strong dark:border-n-strong p-2 box-border z-[9999]"
        >
          <LabelDropdown
            v-if="showSearchDropdownLabel"
            :account-labels="accountLabels"
            :selected-labels="savedLabels"
            :allow-creation="isAdmin"
            @create="createLabel"
            @add="addLabel"
            @remove="removeLabel"
          />
        </div>
      </div>
    </div>
    <Spinner v-else />
    <Teleport to="body">
      <woot-modal
        v-if="createModalVisible"
        v-model:show="createModalVisible"
        @close="hideCreateModal"
      >
        <AddLabelModal
          :prefill-title="prefillTitle"
          @created="addLabel"
          @close="hideCreateModal"
        />
      </woot-modal>
    </Teleport>
  </div>
</template>
