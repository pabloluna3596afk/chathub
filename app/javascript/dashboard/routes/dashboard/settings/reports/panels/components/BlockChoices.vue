<script setup>
import Icon from 'dashboard/components-next/icon/Icon.vue';
defineProps({
  options: { type: Array, required: true },
  modelValue: { type: [String, Number], default: null },
  grid: { type: Boolean, default: false },
});
defineEmits(['update:modelValue']);
</script>

<template>
  <div class="grid gap-2" :class="{ 'grid-cols-2': grid }">
    <button
      v-for="option in options"
      :key="option.value"
      type="button"
      class="flex min-w-0 items-center gap-2 rounded-lg !border !border-solid p-2.5 text-start text-sm hover:bg-n-alpha-2 focus-visible:outline focus-visible:outline-2 focus-visible:outline-n-brand"
      :class="[
        modelValue === option.value
          ? 'border-n-brand bg-n-blue-2 text-n-blue-11'
          : 'border-n-weak bg-n-solid-1 text-n-slate-12',
        { 'flex-col !items-start': grid && option.icon },
      ]"
      :aria-pressed="modelValue === option.value"
      @click="$emit('update:modelValue', option.value)"
    >
      <Icon
        v-if="option.icon"
        :icon="option.icon"
        class="size-4 shrink-0 text-n-blue-11"
      />
      <span class="min-w-0 flex-1"
        ><span class="block">{{ option.label }}</span
        ><span v-if="option.hint" class="block text-xs text-n-slate-11">{{
          option.hint
        }}</span></span
      >
      <span
        v-if="option.tag"
        class="rounded bg-n-alpha-2 px-1.5 py-0.5 text-xs text-n-slate-11"
        >{{ option.tag }}</span
      >
      <span
        v-if="option.suggested"
        class="rounded bg-n-teal-2 px-1 py-0.5 text-xs text-n-teal-11"
        >{{ $t('PANEL_BLOCKS.SUGGESTED') }}</span
      >
    </button>
  </div>
</template>
