<script setup>
import { computed, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import { useAlert } from 'dashboard/composables';
import { useMapGetter, useStore } from 'dashboard/composables/store';
import { useAccount } from 'dashboard/composables/useAccount';
import Button from 'dashboard/components-next/button/Button.vue';
import Label from 'dashboard/components/ui/Label.vue';
import { tintStylesFromHex } from 'dashboard/helper/colorHelper';
import { CHAT_ACTION_TOOLTIP_CLASS } from 'dashboard/helper/chatActionTooltip';
import labelSuggestionsAPI from 'dashboard/api/captain/labelSuggestions';

// The label ChatHub proposes for a chat, drawn as the label it would become, only with a dashed line. ✓ puts it through the
// normal labelling path (so it triggers exactly what labelling by hand triggers); × dismisses it for the whole team.
// Nothing is ever labelled on its own, and nothing is sent to the customer. The server decides whether there is a
// proposal at all (switch on, chat open, no labels, label ready in "only ready" mode); this only draws it.
const props = defineProps({
  chat: { type: Object, required: true },
  // Which real label it looks like: 'card' the small one of the chat list, 'details' the one of the conversation
  // details panel, 'pane' the same one floating over the chat (solid behind, to read over bubbles), 'row' the one of
  // the expanded (table) list.
  size: {
    type: String,
    default: 'card',
    validator: v => ['card', 'details', 'pane', 'row'].includes(v),
  },
  // Play the entrance when the chip is mounted, not only when it shows up later.
  appear: { type: Boolean, default: false },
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
// ✓ sits inside the label and has a comfortable invisible target; × is a small corner badge whose target is only
// what is drawn, so dismissing takes aim.
const TARGET =
  "!relative shrink-0 !rounded-full before:absolute before:left-1/2 before:top-1/2 before:-translate-x-1/2 before:-translate-y-1/2 before:content-['']";
const ACCEPT_CLASS = `${TARGET} !size-3 !text-current [&>span]:!text-xs before:![height:2rem] before:![width:1.75rem]`;
const DISMISS_CLASS = `${TARGET} !size-4 !bg-n-solid-1 !outline-n-strong shadow-sm hover:enabled:!bg-n-slate-3 [&>span]:!text-xs before:![height:1rem] before:![width:1rem]`;

// Where the real label is about to appear, the leaving proposal is lifted out of the flow and fades on top of it,
// so the new label does not get pushed aside and then jump back.
const pinInPlace = el => {
  if (props.size === 'pane') return;
  const { offsetLeft, offsetTop, offsetWidth } = el;
  Object.assign(el.style, {
    position: 'absolute',
    left: `${offsetLeft}px`,
    top: `${offsetTop}px`,
    width: `${offsetWidth}px`,
    margin: '0',
  });
};
const tooltip = text => ({
  content: text,
  placement: 'bottom',
  popperClass: CHAT_ACTION_TOOLTIP_CLASS,
});

const accept = async () => {
  if (busy.value) return;
  busy.value = true;
  const accepted = label.value.title;
  try {
    await store.dispatch('conversationLabels/update', {
      conversationId: props.chat.id,
      labels: [accepted],
    });
    if (store.getters['conversationLabels/getUIFlags'].isError) {
      useAlert(t('LABEL_SUGGESTIONS.CHIP.ERROR'));
    } else {
      // Every chip of this chat reads the same store value, so they all leave at once.
      store.dispatch('setLabelSuggestion', {
        id: props.chat.id,
        label_suggestion: null,
        // The list draws its labels from the chat itself: give it the accepted one without waiting for the server.
        labels: [accepted],
      });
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
  <Transition
    :appear="appear"
    enter-active-class="transition duration-200 ease-out motion-reduce:transition-none"
    enter-from-class="opacity-0 scale-90"
    leave-active-class="pointer-events-none transition duration-150 ease-in motion-reduce:transition-none"
    leave-to-class="opacity-0 scale-90"
    @before-leave="pinInPlace"
  >
    <span
      v-if="visible"
      role="group"
      :aria-label="t('LABEL_SUGGESTIONS.CHIP.ARIA', { label: label.title })"
      data-testid="label-suggestion-chip"
      class="relative inline-flex min-w-0 max-w-full"
      :class="{ 'rounded-[4px] bg-n-solid-1 shadow-md': size === 'pane' }"
      @click.stop
      @pointerdown.stop
    >
      <span
        v-if="size === 'row'"
        data-testid="label-suggestion-label"
        class="inline-flex min-w-0 items-center gap-0.5 rounded-md border border-dashed py-0.5 pe-2 ps-1.5 text-xxs font-medium"
        :style="tintStylesFromHex(label.color)"
      >
        <Button
          v-tooltip="tooltip(t('LABEL_SUGGESTIONS.CHIP.ACCEPT'))"
          type="button"
          intent="tertiary"
          size="xs"
          icon="i-lucide-check"
          data-testid="label-suggestion-accept"
          :aria-label="t('LABEL_SUGGESTIONS.CHIP.ACCEPT')"
          :disabled="busy"
          :class="ACCEPT_CLASS"
          title=""
          @click.stop.prevent="accept"
        />
        <span class="min-w-0 truncate">{{ label.title }}</span>
      </span>
      <Label
        v-else
        data-testid="label-suggestion-label"
        variant="dashed"
        :title="label.title"
        :description="label.description"
        :color="label.color"
        :small="size === 'card'"
        title-class="-ms-0.5 pe-[0.6875rem] ps-0 text-sm"
        class="!m-0"
      >
        <template #before>
          <Button
            v-tooltip="tooltip(t('LABEL_SUGGESTIONS.CHIP.ACCEPT'))"
            type="button"
            intent="tertiary"
            size="xs"
            icon="i-lucide-check"
            data-testid="label-suggestion-accept"
            :aria-label="t('LABEL_SUGGESTIONS.CHIP.ACCEPT')"
            :disabled="busy"
            class="!ms-[0.5625rem]"
            :class="[ACCEPT_CLASS]"
            title=""
            @click.stop.prevent="accept"
          />
        </template>
      </Label>
      <span class="absolute -end-2.5 -top-1.5 z-10 flex">
        <Button
          v-tooltip="tooltip(t('LABEL_SUGGESTIONS.CHIP.DISMISS'))"
          type="button"
          intent="tertiary"
          size="xs"
          icon="i-lucide-x"
          data-testid="label-suggestion-dismiss"
          :aria-label="t('LABEL_SUGGESTIONS.CHIP.DISMISS')"
          :disabled="busy"
          :class="DISMISS_CLASS"
          @click.stop.prevent="dismiss"
        />
      </span>
    </span>
  </Transition>
</template>
