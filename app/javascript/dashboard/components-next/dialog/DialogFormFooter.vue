<script setup>
// The shared dialog footer for forms that own their buttons: Cancel and the
// action sit on the right, at their natural width (equal halves on phones).
</script>

<template>
  <div
    class="flex items-center justify-end w-full gap-2 max-md:gap-3 max-md:[&>*]:flex-1"
  >
    <slot />
  </div>
</template>
