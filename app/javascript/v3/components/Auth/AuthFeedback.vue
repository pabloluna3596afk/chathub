<script setup>
defineProps({
  error: Boolean,
});
</script>

<template>
  <div
    :role="error ? 'alert' : 'status'"
    :aria-live="error ? 'assertive' : 'polite'"
    aria-atomic="true"
    class="flex min-w-0 items-start gap-2 rounded-lg px-3 py-2 text-ctl leading-[1.125rem] motion-safe:animate-fade-in-up motion-safe:[animation-duration:200ms]"
    :class="
      error ? 'bg-n-ruby-3 text-n-ruby-11' : 'bg-n-slate-3 text-n-slate-11'
    "
  >
    <slot name="icon">
      <span
        class="mt-0.5 size-3.5 shrink-0"
        :class="error ? 'i-lucide-circle-alert' : 'i-lucide-circle-check'"
        aria-hidden="true"
      />
    </slot>
    <div class="min-w-0 flex-1 break-words"><slot /></div>
  </div>
</template>
