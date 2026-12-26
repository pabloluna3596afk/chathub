<script setup>
import { computed, inject } from 'vue';

// The shared dialog footer for forms that own their buttons. Inside a Dialog it
// moves into the dialog's fixed footer, so a scrolling body never hides it; the
// submit button reaches its form through the `form` attribute. Outside a Dialog
// it renders in place. Cancel and the action sit on the right at natural width
// (equal halves on phones).
const footerTarget = inject('dialogFooterTarget', null);
const target = computed(() => footerTarget?.value || null);
</script>

<template>
  <Teleport :to="target || 'body'" :disabled="!target">
    <div
      class="flex items-center justify-end w-full gap-2 max-md:flex-wrap max-md:gap-3 max-md:[&>*]:flex-1"
    >
      <slot />
    </div>
  </Teleport>
</template>
