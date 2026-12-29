<script setup>
import { computed, inject, nextTick, ref, watch } from 'vue';
import { useStore } from 'vuex';
import { useElementBounding } from '@vueuse/core';
import Button from 'next/button/Button.vue';
import { useI18n } from 'vue-i18n';
import { useAlert } from 'dashboard/composables';
import { useContactName } from 'dashboard/composables/useContactName';
import MessageApi from 'dashboard/api/inbox/message';
import Popover from 'next/popover/Popover.vue';
import ReactionPicker from './ReactionPicker.vue';
import { CHAT_ACTION_MENU_SURFACE_CLASS } from 'dashboard/helper/chatActionMenu';
import { CHAT_ACTION_TOOLTIP_CLASS } from 'dashboard/helper/chatActionTooltip';

const props = defineProps({
  messageId: { type: Number, required: true },
  conversationId: { type: Number, required: true },
  reactions: { type: Object, default: () => ({}) },
  contact: { type: Object, default: () => ({}) },
  unavailableReason: { type: String, default: '' },
  pickerOnly: { type: Boolean, default: false },
  enabled: { type: Boolean, default: true },
  container: { type: Object, default: null },
});
const emit = defineEmits(['selected']);
const store = useStore();
const { t } = useI18n();
const { contactDisplayName } = useContactName();
const saving = ref(false);
const picker = ref(null);
const expanded = ref(false);
const MIN_HOVER_BAR_WIDTH = 280;
const sidebar = inject('conversationSidebar', ref(null));
const sidebarBounds = useElementBounding(sidebar);
const containerBounds = useElementBounding(computed(() => props.container));
const visibleBounds = computed(() => {
  const left = containerBounds.left.value;
  const right = containerBounds.right.value;
  const panelLeft = sidebarBounds.left.value;
  const panelRight = sidebarBounds.right.value;
  if (!sidebarBounds.width.value || panelLeft >= right || panelRight <= left) {
    return { left, right };
  }
  return panelLeft > left
    ? { left, right: panelLeft }
    : { left: panelRight, right };
});
const compactPreview = computed(
  () =>
    props.container &&
    visibleBounds.value.right - visibleBounds.value.left <
      MIN_HOVER_BAR_WIDTH &&
    !expanded.value
);
const expand = async () => {
  picker.value.pin();
  expanded.value = true;
  await nextTick();
  picker.value.updatePosition();
};
defineExpose({ close: () => picker.value?.hide() });
// Reply is 32 px wide and starts 12 px after the bubble; Popover adds the shared 8 px gap.
const REPLY_BUTTON_SPACE = 44;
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
const unavailableMessages = computed(() => ({
  MESSAGE: t('CONVERSATION.REACTIONS.UNAVAILABLE.MESSAGE'),
  WINDOW: t('CONVERSATION.REACTIONS.UNAVAILABLE.WINDOW'),
  PERMISSION: t('CONVERSATION.REACTIONS.UNAVAILABLE.PERMISSION'),
  PROVIDER: t('CONVERSATION.REACTIONS.UNAVAILABLE.PROVIDER'),
}));
watch(
  () => props.reactions.business?.failed,
  (failed, previous) => {
    if (failed && !previous) useAlert(t('CONVERSATION.REACTIONS.SEND_FAILED'));
  }
);
const select = async emoji => {
  if (saving.value) return;
  picker.value?.hide();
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
  <Popover
    v-if="enabled && !pickerOnly && !unavailableReason"
    ref="picker"
    side="inline-end"
    align="center"
    :container="expanded ? null : container"
    :horizontal-bounds="expanded || !container ? null : visibleBounds"
    :inline-offset="REPLY_BUTTON_SPACE"
    :surface-class="compactPreview ? '' : CHAT_ACTION_MENU_SURFACE_CLASS"
    :show-content-border="!compactPreview"
    open-on-hover
    manual
    disable-mobile-view
    @hide="expanded = false"
  >
    <slot />
    <template #content>
      <Button
        v-if="compactPreview"
        v-tooltip.bottom="{
          content: $t('CONVERSATION.REACTIONS.OPEN'),
          popperClass: CHAT_ACTION_TOOLTIP_CLASS,
        }"
        data-reaction-trigger
        intent="tertiary"
        icon="i-lucide-smile"
        class="!size-8 !p-0 !rounded-full !bg-n-solid-3 hover:enabled:!bg-n-solid-3 !text-n-slate-12 shadow-md outline outline-1 outline-n-strong"
        :aria-label="$t('CONVERSATION.REACTIONS.OPEN')"
        @click.stop="expand"
      />
      <ReactionPicker
        v-else
        :selected="reactions.business?.emoji"
        :disabled="saving"
        @select="select"
      />
    </template>
  </Popover>
  <slot v-else-if="!pickerOnly" />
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
      class="inline-flex items-center rounded-full bg-n-solid-2 px-2 py-0.5 text-sm shadow-sm border border-n-weak"
      :aria-label="reaction.label"
      >{{ reaction.emoji }}</span
    >
  </div>
  <ReactionPicker
    v-if="pickerOnly && !unavailableReason"
    :selected="reactions.business?.emoji"
    :disabled="saving"
    @select="select"
  />
  <p
    v-if="pickerOnly && unavailableReason"
    class="m-0 max-w-64 px-2.5 py-1.5 text-xs text-n-slate-11"
    data-reaction-unavailable
  >
    {{ unavailableMessages[unavailableReason] }}
  </p>
</template>
