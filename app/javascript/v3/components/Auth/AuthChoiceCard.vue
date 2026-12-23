<script setup>
import { CRM_RAISED_SURFACE } from 'dashboard/helper/crmSurface';

defineProps({
  name: { type: String, required: true },
  value: { type: String, required: true },
  label: { type: String, required: true },
  description: { type: String, required: true },
  icon: { type: String, required: true },
  first: Boolean,
  disabled: Boolean,
  invalid: Boolean,
  required: Boolean,
  compact: Boolean,
});
const model = defineModel({ type: String, required: true });
const ARROW_STEPS = { ArrowRight: 1, ArrowDown: 1, ArrowLeft: -1, ArrowUp: -1 };
const onKeydown = event => {
  const step = ARROW_STEPS[event.key];
  if (!step) return;
  event.preventDefault();
  const radios = [
    ...event.currentTarget
      .closest('[role="radiogroup"]')
      .querySelectorAll('input[type="radio"]'),
  ];
  const next =
    radios[
      (radios.indexOf(event.currentTarget) + step + radios.length) %
        radios.length
    ];
  next.click();
  next.focus();
};
</script>

<template>
  <label class="relative min-w-0 cursor-pointer">
    <input
      v-model="model"
      type="radio"
      role="radio"
      :name="name"
      :value="value"
      :disabled="disabled"
      :required="required"
      :aria-invalid="invalid"
      :tabindex="model === value || (!model && first) ? 0 : -1"
      class="peer sr-only"
      @keydown="onKeydown"
    />
    <span
      class="flex h-full gap-2 text-start peer-focus-visible:outline peer-focus-visible:outline-2 peer-focus-visible:outline-offset-2 peer-focus-visible:outline-n-brand peer-disabled:cursor-not-allowed peer-disabled:opacity-60"
      :class="[
        compact
          ? 'min-h-[2.875rem] flex-row items-center rounded-lg border border-crm-menu-border px-3 py-[0.4375rem] text-crm-menu-text dark:border-crm-menu-border-dark dark:text-crm-menu-text-dark peer-checked:border-n-brand dark:peer-checked:border-n-brand'
          : 'min-h-20 flex-col rounded-xl border border-n-slate-9 p-3 text-n-slate-12 hover:border-n-slate-11 hover:bg-n-slate-2 peer-checked:border-n-brand peer-checked:bg-n-blue-2 dark:border-n-slate-10 dark:peer-checked:border-n-brand',
        compact && model === value && CRM_RAISED_SURFACE,
      ]"
    >
      <span
        :class="[
          icon,
          compact ? 'size-4' : 'size-5',
          compact && model === value && 'text-n-brand',
        ]"
        class="shrink-0"
        aria-hidden="true"
      />
      <span class="min-w-0" :class="compact ? 'pe-3' : 'space-y-1'">
        <span
          class="block break-words font-medium"
          :class="
            compact
              ? model === value
                ? '!font-medium text-[0.8125rem] leading-4 text-crm-menu-strong dark:text-crm-menu-strong-dark'
                : '!font-medium text-[0.8125rem] leading-4 text-crm-menu-text dark:text-crm-menu-text-dark'
              : 'text-sm leading-5'
          "
          >{{ label }}</span
        >
        <span
          class="block break-words"
          :class="
            compact
              ? 'text-xs font-normal leading-[0.875rem] text-crm-menu-text dark:text-crm-menu-text-dark'
              : 'text-sm leading-5 text-n-slate-11'
          "
          >{{ description }}</span
        >
      </span>
    </span>
    <span
      class="i-lucide-circle-check absolute hidden text-n-brand peer-checked:block"
      :class="
        compact ? 'end-2 top-1/2 size-3 -translate-y-1/2' : 'end-3 top-3 size-4'
      "
      aria-hidden="true"
    />
  </label>
</template>
