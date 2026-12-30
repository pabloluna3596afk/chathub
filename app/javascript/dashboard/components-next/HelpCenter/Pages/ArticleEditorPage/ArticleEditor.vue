<script setup>
import { ref, computed, watch, useTemplateRef } from 'vue';
import SaveBar from 'dashboard/components-next/SaveBar.vue';
import { useFormSave } from 'dashboard/composables/useFormSave';
import { onBeforeRouteLeave } from 'vue-router';
import { useI18n } from 'vue-i18n';
import { useAlert } from 'dashboard/composables';
import { useMapGetter } from 'dashboard/composables/store.js';
import { ARTICLE_EDITOR_MENU_OPTIONS } from 'dashboard/constants/editor';

import HelpCenterLayout from 'dashboard/components-next/HelpCenter/HelpCenterLayout.vue';
import TextArea from 'dashboard/components-next/textarea/TextArea.vue';
import FullEditor from 'dashboard/components/widgets/WootWriter/FullEditor.vue';
import ArticleEditorHeader from 'dashboard/components-next/HelpCenter/Pages/ArticleEditorPage/ArticleEditorHeader.vue';
import ArticleEditorControls from 'dashboard/components-next/HelpCenter/Pages/ArticleEditorPage/ArticleEditorControls.vue';
import ArticleDiffPanel from 'dashboard/components-next/HelpCenter/Pages/ArticleEditorPage/ArticleDiffPanel.vue';
import ArticleVersionHistoryPanel from './ArticleVersionHistoryPanel.vue';

const props = defineProps({
  persist: { type: Function, default: null },
  article: {
    type: Object,
    default: () => ({}),
  },
  isUpdating: {
    type: Boolean,
    default: false,
  },
  isSaved: {
    type: Boolean,
    default: false,
  },
  isRestoring: { type: Boolean, default: false },
});

const emit = defineEmits([
  'saveArticle',
  'goBack',
  'setAuthor',
  'setCategory',
  'previewArticle',
  'createArticle',
  'restoreVersion',
]);

const { t } = useI18n();

const isNewArticle = computed(() => !props.article?.id);

// Prefer the draft; `??` keeps a deliberately-cleared empty string instead of
// falling back to the live value.
const effectiveTitle = () =>
  props.article?.draftTitle ?? props.article?.title ?? '';
const effectiveContent = () =>
  props.article?.draftContent ?? props.article?.content ?? '';

const hasPendingChanges = computed(
  () => props.article?.draftTitle != null || props.article?.draftContent != null
);

const localTitle = ref(effectiveTitle());
const localContent = ref(effectiveContent());

const diffPanelRef = ref(null);
const historyPanelRef = ref(null);
const articleUiFlags = useMapGetter('articles/uiFlags');
const editorRef = useTemplateRef('editorRef');

const hasPendingUploads = () => !!editorRef.value?.hasPendingUploads();

// Files picked between the create dispatch and its redirect would die with
// this editor instance; hold them off for that window.
const uploadsBlockedMessage = computed(() => {
  if (props.isRestoring) {
    return t(
      'HELP_CENTER.EDIT_ARTICLE_PAGE.VERSION_HISTORY.RESTORE_IN_PROGRESS'
    );
  }
  return isNewArticle.value && props.isUpdating
    ? t('HELP_CENTER.EDIT_ARTICLE_PAGE.HEADER.CREATE_IN_PROGRESS')
    : '';
});

onBeforeRouteLeave(() => {
  // Always let the post-create redirect through: blocking it strands a "new"
  // page whose article already exists, and the next blur would duplicate it.
  if (isNewArticle.value && props.isUpdating) return true;
  if (!hasPendingUploads()) return true;
  useAlert(t('HELP_CENTER.EDIT_ARTICLE_PAGE.HEADER.UPLOAD_IN_PROGRESS'));
  return false;
});

const editorResets = ref(0);
const agents = useMapGetter('agents/getAgents');
const categories = useMapGetter('categories/allCategories');
const attributesFromArticle = () => ({
  author_id: props.article?.author?.id ?? null,
  category_id: props.article?.category?.id ?? null,
  slug: props.article?.slug ?? '',
  meta: {
    title: props.article?.meta?.title || '',
    description: props.article?.meta?.description || '',
    tags: [...(props.article?.meta?.tags || [])],
  },
});
const attributes = ref(attributesFromArticle());
const persistDraft = async () => {
  if (!localTitle.value.trim() || props.isRestoring) return false;
  if (hasPendingUploads()) {
    useAlert(t('HELP_CENTER.EDIT_ARTICLE_PAGE.HEADER.UPLOAD_IN_PROGRESS'));
    return false;
  }
  if (props.persist)
    return props.persist({
      title: localTitle.value,
      content: localContent.value,
      ...JSON.parse(JSON.stringify(attributes.value)),
    });
  return false;
};
const formSave = useFormSave({
  read: () => ({
    title: localTitle.value,
    content: localContent.value,
    attributes: attributes.value,
  }),
  restore: saved => {
    localTitle.value = saved.title;
    localContent.value = saved.content;
    attributes.value = saved.attributes;
    editorResets.value += 1;
  },
  persist: persistDraft,
  errorMessage: () => t('HELP_CENTER.EDIT_ARTICLE_PAGE.API.ERROR'),
});
const isSaving = formSave.saving;
const syncLocalState = () => {
  localTitle.value = effectiveTitle();
  localContent.value = effectiveContent();
  attributes.value = attributesFromArticle();
  editorResets.value += 1;
  formSave.accept();
};
const editorSessionId = computed(
  () => `${props.article?.id || 'new'}-${editorResets.value}`
);
const controlsArticle = computed(() => ({
  ...props.article,
  ...attributes.value,
  title: localTitle.value,
  draftTitle: localTitle.value,
  author:
    agents.value.find(agent => agent.id === attributes.value.author_id) ||
    props.article.author,
  category:
    categories.value.find(
      category => category.id === attributes.value.category_id
    ) || props.article.category,
}));
const stageAttributes = values => {
  if (isNewArticle.value) emit('saveArticle', values);
  else Object.assign(attributes.value, values);
};

// Reseed on article switch or once a draft is published/discarded; close the
// diff panel in the latter case since there's nothing left to compare.
watch(
  [() => props.article?.id, hasPendingChanges],
  ([id, pending], [prevId, prevPending]) => {
    if ((id && id !== prevId) || (prevPending && !pending)) syncLocalState();
    if (prevPending && !pending) diffPanelRef.value?.close();
  }
);

const scheduleSave = () => {
  if (!props.isRestoring && isNewArticle.value)
    emit('saveArticle', {
      title: localTitle.value,
      content: localContent.value,
    });
};

// A create blocked by uploads re-runs on the next content change once they
// settle — upload completion and card removal both land here as doc changes.
const pendingCreate = ref(false);

const retryPendingCreate = () => {
  if (!pendingCreate.value || hasPendingUploads()) return;
  pendingCreate.value = false;
  if (!localTitle.value.trim()) return;
  emit('createArticle', {
    title: localTitle.value,
    content: localContent.value,
  });
};

const articleTitle = computed({
  get: () => localTitle.value,
  set: value => {
    localTitle.value = value;
    scheduleSave();
  },
});

const articleContent = computed({
  get: () => localContent.value,
  set: content => {
    localContent.value = content;
    retryPendingCreate();
    scheduleSave();
  },
});

const onClickGoBack = () => {
  emit('goBack');
};

const setAuthorId = authorId => {
  emit('setAuthor', authorId);
};

const setCategoryId = categoryId => {
  emit('setCategory', categoryId);
};

const previewArticle = () => {
  emit('previewArticle');
};

const restoreVersion = versionId => {
  if (
    isSaving.value ||
    props.isUpdating ||
    props.isRestoring ||
    articleUiFlags.value(props.article.id).isUpdating
  ) {
    useAlert(t('HELP_CENTER.EDIT_ARTICLE_PAGE.HEADER.SAVE_IN_PROGRESS'));
    return;
  }
  if (hasPendingUploads()) {
    useAlert(t('HELP_CENTER.EDIT_ARTICLE_PAGE.HEADER.UPLOAD_IN_PROGRESS'));
    return;
  }
  historyPanelRef.value?.close();
  emit('restoreVersion', versionId);
};

defineExpose({ syncLocalState });

const handleCreateArticle = event => {
  if (!isNewArticle.value) return;
  const title = event?.target?.value || '';
  if (!title.trim()) return;
  // Creating navigates to the edit route, which would unmount mid-upload.
  if (hasPendingUploads()) {
    pendingCreate.value = true;
    useAlert(t('HELP_CENTER.EDIT_ARTICLE_PAGE.HEADER.UPLOAD_IN_PROGRESS'));
    return;
  }
  emit('createArticle', { title, content: localContent.value });
};
</script>

<template>
  <HelpCenterLayout
    :show-header-title="false"
    :show-pagination-footer="false"
    :scroll-header="!isNewArticle"
  >
    <template #header-actions>
      <ArticleEditorHeader
        :is-updating="isUpdating"
        :is-saved="isSaved"
        :status="article.status"
        :article-id="article.id"
        :pending-changes="hasPendingChanges"
        :is-saving="isSaving || formSave.hasChanges.value || isRestoring"
        :has-pending-uploads="hasPendingUploads"
        @go-back="onClickGoBack"
        @preview-article="previewArticle"
        @show-diff="diffPanelRef?.open()"
        @show-history="historyPanelRef?.open()"
      />
      <ArticleDiffPanel ref="diffPanelRef" :article="article" />
      <ArticleVersionHistoryPanel
        ref="historyPanelRef"
        :key="article.id"
        :article="article"
        @restore="restoreVersion"
      />
    </template>
    <template #content>
      <div
        :inert="isRestoring"
        class="flex flex-col gap-3 pl-4 mb-3 rtl:pr-3 rtl:pl-0"
      >
        <TextArea
          v-model="articleTitle"
          auto-height
          min-height="4rem"
          custom-text-area-class="!text-[32px] !leading-[48px] !font-medium !tracking-[0.2px]"
          custom-text-area-wrapper-class="border-0 !bg-transparent dark:!bg-transparent !py-0 !px-0"
          :placeholder="
            t('HELP_CENTER.EDIT_ARTICLE_PAGE.DIFF_DIALOG.TITLE_LABEL')
          "
          :autofocus="isNewArticle"
          @blur="handleCreateArticle"
        />
        <ArticleEditorControls
          :key="editorSessionId"
          :deferred="!isNewArticle"
          :article="controlsArticle"
          @save-article="stageAttributes"
          @set-author="setAuthorId"
          @set-category="setCategoryId"
          @preview-article="previewArticle"
        />
      </div>
      <FullEditor
        ref="editorRef"
        v-model="articleContent"
        :inert="isRestoring"
        :editor-id="editorSessionId"
        class="py-0 pb-10 pl-4 rtl:pr-4 rtl:pl-0 h-fit"
        :placeholder="
          t('HELP_CENTER.EDIT_ARTICLE_PAGE.EDIT_ARTICLE.EDITOR_PLACEHOLDER')
        "
        :enabled-menu-options="ARTICLE_EDITOR_MENU_OPTIONS"
        :uploads-blocked-message="uploadsBlockedMessage"
        :autofocus="!isNewArticle"
      />
      <SaveBar
        v-if="!isNewArticle"
        :has-changes="formSave.hasChanges.value"
        :saving="formSave.saving.value"
        :error="formSave.error.value"
        @save="formSave.save"
        @discard="formSave.discard"
      />
    </template>
  </HelpCenterLayout>
</template>

<style lang="scss" scoped>
:deep(.ProseMirror .empty-node::before) {
  @apply text-n-slate-10 text-base;
}

:deep(.ProseMirror-menubar-wrapper) {
  .ProseMirror-woot-style {
    @apply min-h-[15rem] max-h-full;
  }
}

:deep(.ProseMirror-menubar) {
  display: none; // Hide by default
}

:deep(.editor-root .has-selection) {
  .ProseMirror-menubar:not(:has(*)) {
    display: none !important;
  }

  .ProseMirror-menubar {
    @apply rounded-lg !px-3 !py-1.5 z-50 bg-n-background items-center gap-4 ml-0 mb-0 shadow-md outline outline-1 outline-n-weak;
    display: flex;
    top: var(--selection-top, auto) !important;
    left: var(--selection-left, 0) !important;
    width: fit-content !important;
    position: absolute !important;

    .ProseMirror-menuitem {
      @apply ltr:mr-0 rtl:ml-0 size-4 flex items-center;

      .ProseMirror-icon {
        @apply p-0.5 flex-shrink-0 ltr:mr-2 rtl:ml-2;
      }
    }

    .ProseMirror-menu-active {
      @apply bg-n-slate-3;
    }
  }
}
</style>
