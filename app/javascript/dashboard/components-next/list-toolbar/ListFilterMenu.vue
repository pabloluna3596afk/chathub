<script setup>
import { nextTick, ref } from 'vue';
import MenuPopover from 'dashboard/components-next/dropdown-menu/MenuPopover.vue';
import Avatar from 'dashboard/components-next/avatar/Avatar.vue';
import Checkbox from 'dashboard/components-next/checkbox/Checkbox.vue';

defineOptions({ inheritAttrs: false });

const open = defineModel('open', { type: Boolean, default: false });
const popover = ref(null);

const focusFirst = async (selector = '[role^="menuitem"]') => {
  await nextTick();
  popover.value?.menuElement
    ?.querySelector(selector)
    ?.focus({ preventScroll: true });
};

// Enter and Space arrive as clicks without a pointer: only then the focus moves in.
const toggle = event => {
  open.value = !open.value;
  if (open.value && event?.detail === 0) focusFirst();
};

defineExpose({ focusFirst });
</script>

<template>
  <MenuPopover
    v-bind="$attrs"
    ref="popover"
    v-model:open="open"
    chat-menu
    close-on-tab
    align="start"
  >
    <template #trigger>
      <slot name="trigger" :open="open" :toggle="toggle" />
    </template>
    <template #thumbnail="{ item }">
      <Checkbox
        v-if="item.role === 'menuitemcheckbox'"
        inert
        aria-hidden="true"
        tabindex="-1"
        :model-value="item.isChecked"
        class="shrink-0"
      />
      <Avatar
        v-else-if="item.thumbnail"
        :name="item.thumbnail.name"
        :src="item.thumbnail.src"
        :size="20"
        rounded-full
        hide-offline-status
      />
    </template>
    <template #label="{ item }">
      <span class="min-w-0 truncate">{{ item.label }}</span>
    </template>
    <template #trailing-icon="{ item }">
      <span
        v-if="item.count !== undefined"
        class="ms-auto shrink-0 ps-4 tabular-nums text-n-slate-11"
      >
        {{ item.count }}
      </span>
      <span
        v-if="item.summary"
        class="ms-auto max-w-32 truncate ps-4 text-n-slate-11"
      >
        {{ item.summary }}
      </span>
      <span
        v-if="item.opensList"
        aria-hidden="true"
        class="i-lucide-chevron-right size-3 shrink-0 text-n-slate-11 rtl:rotate-180"
      />
      <span
        v-if="item.isSelected"
        aria-hidden="true"
        class="i-lucide-check size-[0.9375rem] shrink-0 text-n-brand"
        :class="{ 'ms-auto': item.count === undefined }"
      />
    </template>
    <template v-if="$slots.footer" #footer>
      <slot name="footer" />
    </template>
  </MenuPopover>
</template>
