<script setup>
defineProps({
  field: { type: String, default: '' },
  from: { type: String, default: '' },
  to: { type: String, required: true },
});
</script>

<template>
  <p class="m-0 break-words text-ctl text-n-slate-11">
    <span v-if="field" class="font-medium">{{ field }}: </span>
    <template v-if="from">
      {{ from }}
      <span aria-hidden="true">{{ '→' }}</span>
      <span class="sr-only">{{ $t('GENERAL.TABLE.CHANGED_TO') }}</span>
    </template>
    {{ to }}
  </p>
</template>
