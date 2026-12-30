<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';

const props = defineProps({
  expressions: { type: Array, default: () => [] },
  outcome: { type: String, default: 'empty' },
});
const { t } = useI18n();
const warning = computed(() => {
  if (props.outcome === 'template')
    return t('VARIABLE_PICKER.UNKNOWN_PREVIEW_TEMPLATE');
  if (props.outcome === 'campaign')
    return t('VARIABLE_PICKER.UNKNOWN_PREVIEW_CAMPAIGN');
  if (props.outcome === 'code')
    return t('VARIABLE_PICKER.UNKNOWN_PREVIEW_CODE');
  return t('VARIABLE_PICKER.UNKNOWN_PREVIEW_EMPTY');
});
</script>

<template>
  <span
    v-if="expressions.length"
    role="status"
    class="inline-flex max-w-full flex-wrap items-center gap-1 rounded bg-n-amber-3 px-1.5 py-1 text-xs text-n-amber-12"
    data-variable-preview-warning
  >
    <span
      v-for="expression in expressions"
      :key="expression"
      class="break-all font-medium"
    >
      {{ expression.slice(2, -2).trim() }}
    </span>
    {{ warning }}
  </span>
  <span v-else class="hidden" aria-hidden="true" />
</template>
