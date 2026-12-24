<script setup>
defineProps({
  steps: { type: Array, required: true },
  // 1-based position of the step on screen.
  current: { type: Number, required: true },
});
</script>

<template>
  <ol class="m-0 flex list-none gap-3 p-0">
    <li
      v-for="(step, index) in steps"
      :key="step"
      :aria-current="current === index + 1 ? 'step' : undefined"
      class="flex flex-col justify-end gap-1 text-xs"
      :class="
        current >= index + 1
          ? 'text-crm-menu-strong dark:text-crm-menu-strong-dark'
          : 'text-crm-menu-text dark:text-crm-menu-text-dark'
      "
    >
      <!-- Phones only have room for the name of the current step. -->
      <span :class="{ 'max-sm:sr-only': current !== index + 1 }">
        {{ step }}
      </span>
      <span
        class="block h-1 rounded-full sm:w-full"
        :class="[
          current >= index + 1 ? 'bg-n-brand' : 'bg-n-slate-5',
          current === index + 1 ? 'w-full' : 'w-6',
        ]"
        aria-hidden="true"
      />
    </li>
  </ol>
</template>
