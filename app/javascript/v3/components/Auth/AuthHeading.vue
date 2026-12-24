<script setup>
defineProps({
  title: { type: String, required: true },
  // h2 when the screen is a step inside another page.
  tag: { type: String, default: 'h1' },
});
</script>

<template>
  <header class="mb-5 space-y-1">
    <component
      :is="tag"
      class="m-0 text-[1.375rem] font-semibold leading-7 text-crm-menu-strong dark:text-crm-menu-strong-dark"
    >
      {{ title }}
    </component>
    <p
      v-if="$slots.default"
      class="m-0 break-words text-ctl leading-[1.125rem] !text-crm-menu-text dark:!text-crm-menu-text-dark"
    >
      <slot />
    </p>
  </header>
</template>
