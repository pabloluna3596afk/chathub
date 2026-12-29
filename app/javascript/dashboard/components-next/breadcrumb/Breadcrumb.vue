<script setup>
import { computed, nextTick, ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { useElementSize } from '@vueuse/core';

import Icon from 'dashboard/components-next/icon/Icon.vue';
import EmojiIcon from 'dashboard/components-next/emoji-icon-picker/EmojiIcon.vue';

const props = defineProps({
  items: {
    type: Array,
    required: true,
  },
});

const emit = defineEmits(['click']);

const { t } = useI18n();
const ELLIPSIS = '…';
const root = ref(null);
const list = ref(null);
const collapsed = ref(false);
const { width } = useElementSize(root);
const lastItem = computed(() => props.items.at(-1));
const visibleItems = computed(() =>
  props.items
    .map((item, index) => ({ item, index }))
    .filter(
      ({ index }) =>
        !collapsed.value || index === 0 || index === props.items.length - 1
    )
);
watch(
  [width, () => props.items],
  async () => {
    collapsed.value = false;
    await nextTick();
    if (props.items.length < 3 || !list.value) return;
    collapsed.value =
      list.value.scrollWidth > list.value.clientWidth ||
      [...list.value.querySelectorAll('.truncate')].some(
        element => element.scrollWidth > element.clientWidth
      );
  },
  { immediate: true, flush: 'post', deep: true }
);

const onClick = (item, index) => {
  emit('click', item, index);
};
</script>

<template>
  <nav
    ref="root"
    :aria-label="t('BREADCRUMB.ARIA_LABEL')"
    class="flex h-8 min-w-0 flex-1 items-center overflow-hidden"
  >
    <div class="flex min-w-0 items-center gap-2 md:hidden">
      <button
        v-if="items.length > 1"
        type="button"
        class="flex size-8 shrink-0 items-center justify-center rounded-lg text-n-slate-11 hover:text-n-slate-12"
        :aria-label="items[items.length - 2].label"
        @click="onClick(items[items.length - 2], items.length - 2)"
      >
        <Icon icon="i-lucide-arrow-left" class="size-4 rtl:rotate-180" />
      </button>
      <span class="truncate text-sm text-n-slate-12" aria-current="page">{{
        lastItem?.label
      }}</span>
    </div>
    <ol
      ref="list"
      class="mb-0 hidden w-full min-w-0 items-center whitespace-nowrap md:flex"
    >
      <li
        v-for="{ item, index } in visibleItems"
        :key="index"
        class="flex min-w-0 items-center"
        :class="{ 'min-w-0 flex-1': index === items.length - 1 }"
      >
        <span
          v-if="collapsed && index === items.length - 1"
          class="mx-2 shrink-0 text-n-slate-11"
          aria-hidden="true"
          >{{ ELLIPSIS }}</span
        >
        <Icon
          v-if="index > 0 && !collapsed"
          icon="i-lucide-chevron-right"
          class="flex-shrink-0 mx-2 size-4 text-n-slate-11 dark:text-n-slate-11"
        />

        <!-- Render as button for all except the last item -->
        <button
          v-if="index !== items.length - 1"
          class="inline-flex min-w-0 max-w-56 shrink-0 items-center justify-center gap-2 rounded-lg border-0 p-0 text-sm font-medium text-n-slate-11 outline-transparent hover:text-n-slate-12"
          @click="onClick(item, index)"
        >
          <span class="min-w-0 truncate">{{ item.label }}</span>
        </button>

        <!-- The last breadcrumb item is plain text -->
        <span
          v-else
          aria-current="page"
          class="inline-flex items-center gap-1 text-sm truncate min-w-0"
        >
          <EmojiIcon
            v-if="item.emoji"
            :value="item.emoji"
            :color="item.iconColor"
            class="flex-shrink-0 size-4"
          />
          <span class="truncate text-n-slate-12">{{ item.label }}</span>
        </span>
      </li>
    </ol>
  </nav>
</template>
