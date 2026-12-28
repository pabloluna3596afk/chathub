<script setup>
import { computed, nextTick, ref } from 'vue';
import Button from 'dashboard/components-next/button/Button.vue';
import MenuPopover from 'dashboard/components-next/dropdown-menu/MenuPopover.vue';

const props = defineProps({
  items: { type: Array, required: true },
  label: { type: String, required: true },
});
const emit = defineEmits(['action']);

const root = ref(null);
const open = ref(false);
// The popover tracks scroll and size, so a row only mounts it once it is used.
const isMounted = ref(false);

const sections = computed(() =>
  [
    { items: props.items.filter(item => item.action !== 'delete') },
    { items: props.items.filter(item => item.action === 'delete') },
  ].filter(section => section.items.length)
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
    :class="open ? 'opacity-100' : 'opacity-0'"
  >
    <MenuPopover
      v-if="isMounted"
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
