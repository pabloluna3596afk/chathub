<script setup>
import { computed, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import SidePanel from 'dashboard/components-next/side-panel/SidePanel.vue';
import ArticleDiffContent from './ArticleDiffContent.vue';

const props = defineProps({
  article: { type: Object, default: () => ({}) },
});

const { t } = useI18n();
const panelRef = ref(null);
const liveTitle = computed(() => props.article?.title ?? '');
const liveContent = computed(() => props.article?.content ?? '');

defineExpose({
  open: () => panelRef.value?.open(),
  close: () => panelRef.value?.close(),
});
</script>

<template>
  <SidePanel
    ref="panelRef"
    width="lg"
    :title="t('HELP_CENTER.EDIT_ARTICLE_PAGE.DIFF_DIALOG.TITLE')"
  >
    <template #header>
      <div class="flex flex-col gap-1 min-w-0">
        <div class="flex items-center gap-2">
          <span class="size-2 rounded-full bg-n-amber-9 shrink-0" />
          <h3 class="text-base font-medium leading-6 text-n-slate-12">
            {{ t('HELP_CENTER.EDIT_ARTICLE_PAGE.DIFF_DIALOG.TITLE') }}
          </h3>
        </div>
        <p class="text-sm text-n-slate-11">
          {{ t('HELP_CENTER.EDIT_ARTICLE_PAGE.DIFF_DIALOG.DESCRIPTION') }}
        </p>
      </div>
    </template>
    <ArticleDiffContent
      :from-title="liveTitle"
      :from-content="liveContent"
      :to-title="article.draftTitle ?? liveTitle"
      :to-content="article.draftContent ?? liveContent"
    />
  </SidePanel>
</template>
