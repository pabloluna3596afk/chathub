<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import FileIcon from 'dashboard/components-next/icon/FileIcon.vue';

const props = defineProps({ files: { type: Array, required: true } });
const { t } = useI18n();
const VISIBLE_FILES = 2;
const visibleFiles = computed(() => props.files.slice(0, VISIBLE_FILES));
const remainingFiles = computed(() => props.files.slice(VISIBLE_FILES));
</script>

<template>
  <div class="flex flex-wrap gap-1.5 px-4 pb-3">
    <a
      v-for="file in visibleFiles"
      :key="file.signed_id"
      :href="file.file_url"
      :title="file.filename"
      target="_blank"
      rel="noopener noreferrer"
      class="inline-flex max-w-full items-center gap-1.5 rounded-md border border-n-weak px-2 py-1 text-xs text-n-brand focus-visible:outline focus-visible:outline-2"
    >
      <FileIcon
        :file-type="file.filename.split('.').pop()"
        class="size-4 shrink-0"
      />
      <span class="min-w-0 truncate">{{ file.filename }}</span>
    </a>
    <details v-if="remainingFiles.length" class="group/files w-full min-w-0">
      <summary
        class="flex min-h-8 w-fit cursor-pointer items-center gap-1 rounded-md text-xs text-n-brand focus-visible:outline focus-visible:outline-2"
      >
        <span class="group-open/files:hidden">{{
          t('CANNED_MGMT.FILES.SHOW_ALL', { count: files.length })
        }}</span>
        <span class="hidden group-open/files:inline">{{
          t('CANNED_MGMT.FILES.SHOW_LESS')
        }}</span>
        <span
          class="i-lucide-chevron-down size-3.5 group-open/files:rotate-180"
          aria-hidden="true"
        />
      </summary>
      <div class="mt-1 flex flex-col gap-1.5">
        <a
          v-for="file in remainingFiles"
          :key="file.signed_id"
          :href="file.file_url"
          :title="file.filename"
          target="_blank"
          rel="noopener noreferrer"
          class="flex min-w-0 items-center gap-1.5 rounded-md border border-n-weak px-2 py-1.5 text-xs text-n-brand focus-visible:outline focus-visible:outline-2"
        >
          <FileIcon
            :file-type="file.filename.split('.').pop()"
            class="size-4 shrink-0"
          />
          <span class="min-w-0 break-all">{{ file.filename }}</span>
        </a>
      </div>
    </details>
  </div>
</template>
