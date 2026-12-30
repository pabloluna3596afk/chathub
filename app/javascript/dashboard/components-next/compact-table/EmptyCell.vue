<script setup>
defineProps({ action: { type: String, default: '' } });
</script>

<template>
  <span class="sr-only">{{ $t('GENERAL.TABLE.NO_DATA') }}</span>
  <span
    v-if="action"
    aria-hidden="true"
    class="opacity-0 group-hover/cell:opacity-100 group-focus-within/cell:opacity-100 [@media(hover:none)]:opacity-100"
    >{{ action }}</span
  >
</template>
