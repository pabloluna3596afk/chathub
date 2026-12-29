<script setup>
defineProps({
  label: { type: String, required: true },
  count: { type: Number, default: 0 },
});
</script>

<template>
  <details class="group/activity min-w-0">
    <summary
      class="flex cursor-pointer list-none items-center gap-1.5 rounded py-1 text-ctl font-medium text-n-slate-12 focus-visible:ring-2 focus-visible:ring-n-brand [&::-webkit-details-marker]:hidden"
    >
      <span
        class="i-lucide-chevron-right size-3.5 shrink-0 group-open/activity:rotate-90"
        aria-hidden="true"
      />
      {{ label }}
      <span class="text-xs font-normal text-n-slate-11">{{ count }}</span>
    </summary>
    <div class="mt-2 flex min-w-0 flex-col gap-3"><slot /></div>
  </details>
</template>
