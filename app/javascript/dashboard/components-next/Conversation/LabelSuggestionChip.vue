<script setup>
import { computed, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import { useAlert } from 'dashboard/composables';
import { useMapGetter, useStore } from 'dashboard/composables/store';
import { useAccount } from 'dashboard/composables/useAccount';
import Button from 'dashboard/components-next/button/Button.vue';
import { tintStylesFromHex } from 'dashboard/helper/colorHelper';
import { CHAT_ACTION_TOOLTIP_CLASS } from 'dashboard/helper/chatActionTooltip';
import labelSuggestionsAPI from 'dashboard/api/captain/labelSuggestions';

// The label ChatHub proposes for a chat, drawn where labels live: same colour, dashed line. ✓ puts it through the
// normal labelling path (so it triggers exactly what labelling by hand triggers); × dismisses it for the whole team.
// Nothing is ever labelled on its own, and nothing is sent to the customer. The server decides whether there is a
// proposal at all (switch on, chat open, no labels, label ready in "only ready" mode); this only draws it.
const props = defineProps({
  chat: { type: Object, required: true },
  // 'header' is a little taller than 'card'.
  size: {
    type: String,
    default: 'card',
    validator: v => ['card', 'header'].includes(v),
  },
});

const { t } = useI18n();
const store = useStore();
const accountLabels = useMapGetter('labels/getLabels');
const { currentAccount } = useAccount();
const busy = ref(false);

const label = computed(() => {
  const id = props.chat?.label_suggestion?.label_id;
  return id ? accountLabels.value.find(item => item.id === id) : null;
});
// A person labelling, or closing the chat, makes the proposal disappear without waiting for the server.
const visible = computed(
  () =>
    ['ready', 'all'].includes(
      currentAccount.value?.settings?.label_suggestion_mode
    ) &&
    !!label.value &&
    props.chat.status === 'open' &&
    !props.chat.labels?.length
);
const colors = computed(() => {
  const { backgroundColor, borderColor } = tintStylesFromHex(
    label.value?.color
  );
  return { backgroundColor, borderColor };
});
const tooltip = text => ({
  content: text,
  placement: 'bottom',
  popperClass: CHAT_ACTION_TOOLTIP_CLASS,
});

const accept = async () => {
  if (busy.value) return;
  busy.value = true;
  try {
    await store.dispatch('conversationLabels/update', {
      conversationId: props.chat.id,
      labels: [label.value.title],
    });
    if (store.getters['conversationLabels/getUIFlags'].isError) {
      useAlert(t('LABEL_SUGGESTIONS.CHIP.ERROR'));
    }
  } finally {
    busy.value = false;
  }
};

const dismiss = async () => {
  if (busy.value) return;
  busy.value = true;
  try {
    await labelSuggestionsAPI.dismiss(props.chat.id);
    store.dispatch('setLabelSuggestion', {
      id: props.chat.id,
      label_suggestion: null,
    });
  } catch {
    useAlert(t('LABEL_SUGGESTIONS.CHIP.DISMISS_ERROR'));
  } finally {
    busy.value = false;
  }
};
</script>

<template>
  <div
    v-if="visible"
    role="group"
    :aria-label="t('LABEL_SUGGESTIONS.CHIP.ARIA', { label: label.title })"
    data-testid="label-suggestion-chip"
    class="inline-flex max-w-full min-w-0 items-center gap-1 rounded-md border border-dashed ps-2 pe-1 text-label-small text-n-slate-12"
    :class="size === 'header' ? 'h-8' : 'h-7'"
    :style="colors"
    @click.stop
    @pointerdown.stop
  >
    <span class="min-w-0 truncate">{{ label.title }}</span>
    <Button
      v-tooltip="tooltip(t('LABEL_SUGGESTIONS.CHIP.ACCEPT'))"
      type="button"
      intent="tertiary"
      size="xs"
      icon="i-lucide-check"
      data-testid="label-suggestion-accept"
      :aria-label="t('LABEL_SUGGESTIONS.CHIP.ACCEPT')"
      :disabled="busy"
      class="shrink-0"
      @click.stop.prevent="accept"
    />
    <Button
      v-tooltip="tooltip(t('LABEL_SUGGESTIONS.CHIP.DISMISS'))"
      type="button"
      intent="tertiary"
      size="xs"
      icon="i-lucide-x"
      data-testid="label-suggestion-dismiss"
      :aria-label="t('LABEL_SUGGESTIONS.CHIP.DISMISS')"
      :disabled="busy"
      class="shrink-0"
      @click.stop.prevent="dismiss"
    />
  </div>
</template>
