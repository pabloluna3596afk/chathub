<script setup>
import { ref } from 'vue';

defineProps({
  label: { type: String, required: true },
  disabled: { type: Boolean, default: false },
  open: { type: Boolean, default: false },
});

const button = ref(null);
defineExpose({ focus: options => button.value?.focus(options) });
</script>

<template>
  <button
    ref="button"
    type="button"
    :aria-label="label"
    :aria-disabled="disabled"
    class="group/cell flex min-h-8 w-full min-w-0 items-center gap-1.5 rounded-md px-1.5 text-start text-ctl hover:bg-n-alpha-2 focus-visible:outline focus-visible:outline-2 focus-visible:outline-n-brand aria-disabled:cursor-wait"
    @click.stop
  >
    <span class="flex min-w-0 flex-1 items-center"><slot /></span>
    <span
      aria-hidden="true"
      data-editable-chevron
      class="i-lucide-chevron-down size-3 shrink-0 text-n-slate-11"
      :class="
        open
          ? 'opacity-100'
          : 'opacity-0 group-hover/cell:opacity-100 group-focus-visible/cell:opacity-100 [@media(hover:none)]:opacity-100'
      "
    />
  </button>
</template>
