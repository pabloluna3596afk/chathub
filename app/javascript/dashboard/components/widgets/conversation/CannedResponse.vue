<script setup>
import { computed, inject, ref, onMounted, watch } from 'vue';
import { adaptCannedResponse } from 'dashboard/helper/cannedResponseHelper';
import { useI18n } from 'vue-i18n';
import { picoSearch } from 'shared/helpers/textSearch';
import { useStore, useMapGetter } from 'dashboard/composables/store';
import { resolvePreviewText } from 'dashboard/helper/shortcutPreview';
import { escapeHtml } from 'shared/helpers/HTMLSanitizer';
import FileIcon from 'dashboard/components-next/icon/FileIcon.vue';
import ShortcutPreview from 'dashboard/components-next/preview-picker/ShortcutPreview.vue';
import { useMessageFormatter } from 'shared/composables/useMessageFormatter';
import CaretAnchoredPicker from 'dashboard/components-next/preview-picker/CaretAnchoredPicker.vue';

const props = defineProps({
  focusSearch: { type: Boolean, default: true },
  caretPosition: {
    type: Object,
    default: null,
  },
  searchKey: {
    type: String,
    default: '',
  },
  variables: {
    type: Object,
    default: () => ({}),
  },
});

const emit = defineEmits(['replace', 'close', 'removeTrigger']);

// Characters kept before the match when a snippet has to skip ahead
const SNIPPET_LEAD = 24;
const HIGHLIGHT_CLASS = 'text-n-blue-text';

const store = useStore();
const attachmentChannel = inject('attachmentChannel', ref(null));
const { t } = useI18n();
const { getPlainText, normalizeForSearch, highlightContent } =
  useMessageFormatter();

const cannedResponses = useMapGetter('getCannedResponses');
const uiFlags = useMapGetter('getUIFlags');
// The trigger can already be followed by text, from a draft or a caret moved back onto it
const searchQuery = ref(props.searchKey);

const searchTerm = computed(() => searchQuery.value.trim());
const normalizedTerm = computed(() => normalizeForSearch(searchTerm.value));

// An empty term makes `highlightContent`'s regex match at every position, wrapping the
// whole string in empty spans
const highlightMatches = text =>
  searchTerm.value
    ? highlightContent(escapeHtml(text), searchTerm.value, HIGHLIGHT_CLASS)
    : escapeHtml(text);

const buildSnippet = text => {
  if (!searchTerm.value) return text;

  const normalizedText = normalizeForSearch(text).toLowerCase();
  if (normalizedText.length !== text.length) return text;

  const index = normalizedText.indexOf(normalizedTerm.value.toLowerCase());
  if (index <= SNIPPET_LEAD) return text;

  return `…${text.slice(index - SNIPPET_LEAD)}`;
};

const resolveContent = message =>
  resolvePreviewText(
    message,
    props.variables,
    t('CONVERSATION.PICKER.PREVIEW.MISSING')
  );

const records = computed(() =>
  cannedResponses.value.map(
    ({
      id,
      short_code: shortCode,
      content,
      files = [],
      inline_images: inlineImages = [],
    }) => {
      const resolvedContent = resolveContent(content);
      const resolved = attachmentChannel.value
        ? adaptCannedResponse(
            { content: resolvedContent, files, inline_images: inlineImages },
            attachmentChannel.value
          ).content
        : resolvedContent;
      const plainText = getPlainText(resolved).replace(/\s+/g, ' ').trim();
      return {
        id,
        content,
        resolved,
        shortCode,
        files,
        inlineImages,
        plainText,
        searchShortCode: normalizeForSearch(shortCode),
        searchText: normalizeForSearch(plainText),
      };
    }
  )
);

const filteredRecords = computed(() => {
  if (!searchTerm.value) return records.value;

  return picoSearch(records.value, normalizedTerm.value, [
    { name: 'searchShortCode', weight: 1 },
    'searchText',
  ]);
});

const items = computed(() =>
  filteredRecords.value.map(record => ({
    id: record.id,
    content: record.content,
    files: record.files,
    inlineImages: record.inlineImages,
    resolved: record.resolved,
    label: `/${record.shortCode}`,
    title: highlightMatches(`/${record.shortCode}`),
    subtitle: highlightMatches(buildSnippet(record.plainText)),
  }))
);

const fetchCannedResponses = () => {
  store.dispatch('getCannedResponse', {
    searchKey: props.searchKey,
    usable: true,
  });
};

const onSelect = item =>
  emit('replace', item.content, item.files, item.inlineImages);

watch(
  () => props.searchKey,
  value => {
    searchQuery.value = value;
    fetchCannedResponses();
  }
);

onMounted(fetchCannedResponses);
</script>

<template>
  <CaretAnchoredPicker
    v-model:search="searchQuery"
    :caret-position="caretPosition"
    :focus-search="focusSearch"
    touch-preview
    :items="items"
    :search-placeholder="t('COMBOBOX.SEARCH_PLACEHOLDER')"
    :is-loading="uiFlags.fetchingList"
    :empty-label="
      searchTerm
        ? t('COMBOBOX.EMPTY_SEARCH_RESULTS', { searchTerm })
        : t('COMBOBOX.EMPTY_STATE')
    "
    @select="onSelect"
    @close="emit('close')"
    @remove-trigger="emit('removeTrigger')"
  >
    <template #preview="{ item }">
      <div v-if="item?.files?.length" class="flex flex-col gap-2 px-4 pt-3">
        <span
          v-for="file in item.files"
          :key="file.signed_id"
          class="flex items-center gap-2 rounded-lg border border-n-weak bg-n-alpha-1 p-2 text-xs text-n-slate-12"
        >
          <FileIcon
            :file-type="file.filename.split('.').pop()"
            class="size-5 shrink-0"
          />
          <span class="min-w-0 break-all">{{ file.filename }}</span>
        </span>
      </div>
      <ShortcutPreview :content="item?.resolved || ''" class="px-4 py-3" />
    </template>
  </CaretAnchoredPicker>
</template>
