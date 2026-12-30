<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';

import ImportLogSection from './ImportLogSection.vue';
import { formatDate, sourceObjectLabel } from '../importStatus';

const props = defineProps({
  dataImport: {
    type: Object,
    required: true,
  },
  isOpen: {
    type: Boolean,
    default: false,
  },
  isDownloading: {
    type: Boolean,
    default: false,
  },
});

defineEmits(['toggle', 'download']);

const { t } = useI18n();

const errors = computed(() => props.dataImport?.import_errors || []);

const columns = computed(() => [
  { key: 'error_code', label: t('DATA_IMPORTS.DETAIL.ERROR_CODE') },
  {
    key: 'source',
    label: t('DATA_IMPORTS.DETAIL.SOURCE_OBJECT'),
    value: sourceObjectLabel,
  },
  { key: 'message', label: t('DATA_IMPORTS.DETAIL.MESSAGE') },
  {
    key: 'created_at',
    label: t('DATA_IMPORTS.DETAIL.CREATED'),
    value: row => formatDate(row.created_at),
  },
]);
</script>

<template>
  <ImportLogSection
    :title="$t('DATA_IMPORTS.DETAIL.ERRORS')"
    :count="dataImport.import_errors_count"
    :is-open="isOpen"
    :is-downloading="isDownloading"
    :download-label="$t('DATA_IMPORTS.DETAIL.DOWNLOAD_ERROR_LOGS')"
    :columns="columns"
    :items="errors"
    :empty-message="$t('DATA_IMPORTS.DETAIL.NO_ERRORS')"
    @toggle="$emit('toggle')"
    @download="$emit('download')"
  >
    <template #meta="{ row }">
      <span class="block">{{ sourceObjectLabel(row) }}</span>
      <span class="block whitespace-normal break-words">{{
        row.message || '-'
      }}</span>
      <span class="block">{{ formatDate(row.created_at) }}</span>
    </template>
  </ImportLogSection>
</template>
