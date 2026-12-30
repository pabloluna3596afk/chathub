<script setup>
import { computed, nextTick, ref } from 'vue';
import Button from 'next/button/Button.vue';
import EmojiIconPicker from 'next/emoji-icon-picker/EmojiIconPicker.vue';
import { CHAT_ACTION_TOOLTIP_CLASS } from 'dashboard/helper/chatActionTooltip';

const props = defineProps({
  selected: { type: String, default: '' },
  disabled: { type: Boolean, default: false },
});
const emit = defineEmits(['select']);
const QUICK_REACTIONS = ['👍', '❤️', '😂', '😮', '😢', '🙏'];
const visibleReactions = computed(() =>
  props.selected && !QUICK_REACTIONS.includes(props.selected)
    ? [...QUICK_REACTIONS, props.selected]
    : QUICK_REACTIONS
);
const showFullPicker = ref(false);
const fullPicker = ref(null);
const openFullPicker = async () => {
  showFullPicker.value = true;
  await nextTick();
  fullPicker.value?.$el?.querySelector('input')?.focus();
};
</script>

<template>
  <EmojiIconPicker
    v-if="showFullPicker"
    ref="fullPicker"
    mode="emoji"
    class="!relative !w-[min(22rem,calc(100vw-3rem))] !shadow-none !outline-none"
    @select="emit('select', $event.value)"
  />
  <div v-else data-reaction-picker class="flex w-max items-center gap-0.5 p-1">
    <Button
      v-for="emoji in visibleReactions"
      :key="emoji"
      v-tooltip.bottom="{
        always: true,
        content: $t(
          selected === emoji
            ? 'CONVERSATION.REACTIONS.REMOVE'
            : 'CONVERSATION.REACTIONS.REACT',
          { emoji }
        ),
        popperClass: CHAT_ACTION_TOOLTIP_CLASS,
      }"
      intent="tertiary"
      class="!size-8 !p-0 !text-xl relative before:absolute before:-inset-y-1 before:content-['']"
      :aria-label="
        $t(
          selected === emoji
            ? 'CONVERSATION.REACTIONS.REMOVE'
            : 'CONVERSATION.REACTIONS.REACT',
          { emoji }
        )
      "
      :aria-pressed="selected === emoji"
      :class="
        selected === emoji
          ? '!bg-n-blue-3 !text-n-blue-11 ring-1 ring-inset ring-n-blue-7'
          : ''
      "
      :disabled="disabled"
      @click.stop="emit('select', emoji)"
    >
      {{ emoji }}
    </Button>
    <Button
      v-tooltip.bottom="{
        content: $t('CONVERSATION.REACTIONS.MORE'),
        popperClass: CHAT_ACTION_TOOLTIP_CLASS,
      }"
      intent="tertiary"
      icon="i-lucide-plus"
      class="!size-8 !p-0"
      :aria-label="$t('CONVERSATION.REACTIONS.MORE')"
      :disabled="disabled"
      @click.stop="openFullPicker"
    />
  </div>
</template>
