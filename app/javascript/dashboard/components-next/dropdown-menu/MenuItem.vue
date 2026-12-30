<script setup>
import { computed, onMounted, ref, watch } from 'vue';
import { useResizeObserver } from '@vueuse/core';
import { CHAT_ACTION_TOOLTIP_CLASS } from 'dashboard/helper/chatActionTooltip';
import {
  CHAT_ACTION_MENU_ROW_CLASS,
  CHAT_ACTION_MENU_NEUTRAL_CLASS,
  CHAT_ACTION_MENU_DESTRUCTIVE_CLASS,
} from 'dashboard/helper/chatActionMenu';
const props = defineProps({
  chatMenu: { type: Boolean, default: false },
  selected: { type: Boolean, default: false },
  action: { type: String, default: '' },
  compact: { type: Boolean, default: false },
  disabled: { type: Boolean, default: false },
  title: { type: String, default: '' },
});

const emit = defineEmits(['click']);

defineOptions({ inheritAttrs: false });

const button = ref(null);
const truncated = ref(false);
// A title that is not the label itself, such as why an action is disabled, must always reach the agent.
const isExplanation = ref(false);
const tooltipContainer = ref('body');
const updateTruncation = () => {
  if (!button.value) return;
  isExplanation.value = button.value.textContent.trim() !== props.title.trim();
  truncated.value = [...button.value.querySelectorAll('span')].some(
    element =>
      element.clientWidth > 0 && element.scrollWidth > element.clientWidth
  );
  tooltipContainer.value = button.value.closest('dialog[open]') || 'body';
};
onMounted(updateTruncation);
useResizeObserver(button, updateTruncation);
watch([() => props.title, () => props.disabled], updateTruncation, {
  flush: 'post',
});

// A disabled button gets no mouse events, so the template hangs its reason from a wrapper.
const tooltip = computed(() => ({
  content: props.title,
  disabled: !props.title || (!isExplanation.value && !truncated.value),
  placement: 'right',
  container: tooltipContainer.value,
  popperClass: CHAT_ACTION_TOOLTIP_CLASS,
}));
const buttonClass = computed(() => [
  'min-w-0 border-0 disabled:cursor-not-allowed disabled:pointer-events-none disabled:opacity-50',
  props.chatMenu
    ? [
        CHAT_ACTION_MENU_ROW_CLASS,
        props.action === 'delete'
          ? CHAT_ACTION_MENU_DESTRUCTIVE_CLASS
          : CHAT_ACTION_MENU_NEUTRAL_CLASS,
      ]
    : [
        'inline-flex items-center justify-start w-full text-start whitespace-nowrap transition-colors rounded-lg hover:bg-n-alpha-1 dark:hover:bg-n-alpha-2',
        props.compact ? 'h-7 gap-1.5 px-1.5 py-1' : 'h-8 gap-2 px-2 py-1.5',
        props.action === 'delete' ? 'text-n-ruby-11' : 'text-n-slate-12',
      ],
  props.selected && !props.chatMenu
    ? 'bg-n-alpha-1 dark:bg-n-solid-active'
    : '',
]);
const description = computed(() =>
  isExplanation.value && props.title ? props.title : undefined
);
</script>

<template>
  <span
    v-if="disabled && title"
    v-tooltip="tooltip"
    class="flex w-full min-w-0 cursor-not-allowed"
    @pointerenter="updateTruncation"
  >
    <button
      ref="button"
      v-bind="$attrs"
      type="button"
      disabled
      :class="buttonClass"
      :aria-description="description"
    >
      <slot />
    </button>
  </span>
  <button
    v-else
    ref="button"
    v-tooltip="tooltip"
    v-bind="$attrs"
    type="button"
    :class="buttonClass"
    :disabled="disabled"
    :aria-description="description"
    @pointerenter="updateTruncation"
    @focus="updateTruncation"
    @click="emit('click', $event)"
  >
    <slot />
  </button>
</template>
