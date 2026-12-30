<script setup>
import { computed, ref, watch } from 'vue';
import { useStore } from 'vuex';
import { useI18n } from 'vue-i18n';
import { useAlert } from 'dashboard/composables';
import { useContactName } from 'dashboard/composables/useContactName';
import MessageApi from 'dashboard/api/inbox/message';
import ReactionPicker from './ReactionPicker.vue';
import { CHAT_ACTION_TOOLTIP_CLASS } from 'dashboard/helper/chatActionTooltip';

const props = defineProps({
  messageId: { type: Number, required: true },
  conversationId: { type: Number, required: true },
  reactions: { type: Object, default: () => ({}) },
  contact: { type: Object, default: () => ({}) },
  unavailableReason: { type: String, default: '' },
  pickerOnly: { type: Boolean, default: false },
  enabled: { type: Boolean, default: true },
});
const emit = defineEmits(['selected']);
const store = useStore();
const { t } = useI18n();
const { contactDisplayName } = useContactName();
const saving = ref(false);
const visibleReactions = computed(() =>
  Object.entries(props.reactions)
    .filter(([, reaction]) => reaction.emoji)
    .map(([participant, reaction]) => ({
      participant,
      emoji: reaction.emoji,
      label: t('CONVERSATION.REACTIONS.BY', {
        name:
          participant === 'business'
            ? reaction.userName || t('CONVERSATION.NATIVE_APP')
            : contactDisplayName(props.contact),
        emoji: reaction.emoji,
      }),
    }))
);
watch(
  () => props.reactions.business?.failed,
  (failed, previous) => {
    if (failed && !previous) useAlert(t('CONVERSATION.REACTIONS.SEND_FAILED'));
  }
);
const select = async emoji => {
  if (saving.value) return;
  saving.value = true;
  try {
    const { data } = await MessageApi.react(
      props.conversationId,
      props.messageId,
      emoji
    );
    await store.dispatch('updateMessage', data);
    emit('selected');
  } catch {
    useAlert(t('CONVERSATION.REACTIONS.SEND_FAILED'));
  } finally {
    saving.value = false;
  }
};
</script>

<template>
  <slot v-if="!pickerOnly" />
  <div
    v-if="enabled && !pickerOnly && visibleReactions.length"
    class="flex gap-1 px-1 -mt-1 mb-1 ms-auto relative z-10 w-fit"
    data-message-reactions
  >
    <span
      v-for="reaction in visibleReactions"
      :key="reaction.participant"
      v-tooltip.bottom="{
        always: true,
        content: reaction.label,
        popperClass: CHAT_ACTION_TOOLTIP_CLASS,
      }"
      role="img"
      class="inline-flex items-center rounded-full px-2 py-0.5 text-sm shadow-sm border"
      :class="
        reaction.participant === 'business'
          ? 'bg-n-blue-3 border-n-blue-7 text-n-blue-11'
          : 'bg-n-solid-2 border-n-weak'
      "
      :aria-label="reaction.label"
      >{{ reaction.emoji }}</span
    >
  </div>
  <ReactionPicker
    v-if="enabled && pickerOnly && !unavailableReason"
    :selected="reactions.business?.emoji"
    :disabled="saving"
    @select="select"
  />
</template>
