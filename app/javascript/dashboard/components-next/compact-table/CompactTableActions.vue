<script setup>
import { computed, nextTick, ref } from 'vue';
import { useMediaQuery } from '@vueuse/core';
import Button from 'dashboard/components-next/button/Button.vue';
import MenuPopover from 'dashboard/components-next/dropdown-menu/MenuPopover.vue';
import { CHAT_ACTION_TOOLTIP_CLASS } from 'dashboard/helper/chatActionTooltip';

const props = defineProps({
  items: { type: Array, required: true },
  label: { type: String, required: true },
  mobile: { type: Boolean, default: false },
  forceMenu: { type: Boolean, default: false },
});
const emit = defineEmits(['action']);

const root = ref(null);
const open = ref(false);
const canHover = useMediaQuery('(hover: hover)');
const menuTooltip = computed(() => ({
  content: props.label,
  disabled: open.value || !canHover.value,
  popperClass: CHAT_ACTION_TOOLTIP_CLASS,
}));
// The popover tracks scroll and size, so a row only mounts it once it is used.
const isMounted = ref(false);

const sections = computed(() =>
  [
    { items: props.items.filter(item => item.action !== 'delete') },
    { items: props.items.filter(item => item.action === 'delete') },
  ].filter(section => section.items.length)
);
const orderedItems = computed(() =>
  sections.value.flatMap(section => section.items)
);
const quickActions = computed(
  () => !props.forceMenu && !props.mobile && props.items.length <= 3
);

const mountAndOpen = async () => {
  isMounted.value = true;
  await nextTick();
  root.value?.querySelector('button')?.focus({ preventScroll: true });
  open.value = true;
};
</script>

<template>
  <div
    ref="root"
    class="flex justify-end group-hover:opacity-100 group-focus-within:opacity-100 focus-within:opacity-100 [@media(hover:none)]:opacity-100"
    :class="mobile || open ? 'opacity-100' : 'opacity-0'"
  >
    <template v-if="quickActions">
      <Button
        v-for="item in orderedItems"
        :key="item.action"
        v-tooltip="{
          content: item.label,
          disabled: !canHover,
          popperClass: CHAT_ACTION_TOOLTIP_CLASS,
        }"
        :icon="item.icon"
        :intent="item.action === 'delete' ? 'destructive' : 'tertiary'"
        size="xs"
        :aria-label="item.label"
        :disabled="item.disabled"
        :class="{
          '!bg-transparent !text-n-ruby-11 hover:!bg-n-ruby-3':
            item.action === 'delete',
        }"
        @click.stop="emit('action', item)"
      />
    </template>
    <MenuPopover
      v-else-if="isMounted"
      v-model:open="open"
      chat-menu
      show-section-dividers
      panel-class=""
      :menu-sections="sections"
      :label="label"
      @action="emit('action', $event)"
    >
      <template #trigger="{ toggle }">
        <Button
          v-tooltip="menuTooltip"
          icon="i-lucide-ellipsis-vertical"
          color="slate"
          variant="ghost"
          size="xs"
          :aria-label="label"
          aria-haspopup="dialog"
          :aria-expanded="open"
          @click="toggle"
        />
      </template>
    </MenuPopover>
    <Button
      v-else
      v-tooltip="menuTooltip"
      icon="i-lucide-ellipsis-vertical"
      color="slate"
      variant="ghost"
      size="xs"
      :aria-label="label"
      aria-haspopup="dialog"
      aria-expanded="false"
      @click="mountAndOpen"
    />
  </div>
</template>
