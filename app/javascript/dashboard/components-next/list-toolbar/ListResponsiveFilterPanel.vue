<script setup>
import { computed, nextTick, onBeforeUnmount, ref, watch } from 'vue';
import { useEventListener, useMediaQuery } from '@vueuse/core';
import Button from 'dashboard/components-next/button/Button.vue';
import MenuPopover from 'dashboard/components-next/dropdown-menu/MenuPopover.vue';
import { showModal } from 'dashboard/helper/overlayFocus';
import ListFilterAccordion from './ListFilterAccordion.vue';
import { isNarrowing } from './filterState';

const props = defineProps({
  filters: { type: Array, required: true },
  resultLabel: { type: String, required: true },
});
const emit = defineEmits(['change', 'clear']);
const open = ref(false);
const isSheet = useMediaQuery('(max-width: 480px)');
const dialog = ref(null);
const trigger = ref(null);
const accordion = ref(null);
const popover = ref(null);
const count = computed(() => props.filters.filter(isNarrowing).length);
const HISTORY_KEY = 'listFilterSheet';
let historyEntry = false;
const close = () => {
  open.value = false;
  trigger.value?.$el.focus({ preventScroll: true });
};
useEventListener(window, 'popstate', () => {
  if (!historyEntry) return;
  historyEntry = false;
  close();
});
watch(open, async value => {
  if (value && isSheet.value) {
    window.history.pushState(
      { ...window.history.state, [HISTORY_KEY]: true },
      ''
    );
    historyEntry = true;
  } else if (!value && historyEntry) {
    historyEntry = false;
    if (window.history.state?.[HISTORY_KEY]) window.history.back();
  }
  await nextTick();
  if (value && dialog.value) showModal(dialog.value);
});
watch(isSheet, close);
onBeforeUnmount(() => {
  if (historyEntry && window.history.state?.[HISTORY_KEY])
    window.history.back();
});
const toggle = async event => {
  open.value = !open.value;
  if (open.value && event.detail === 0 && !isSheet.value) {
    await nextTick();
    popover.value?.menuElement
      ?.querySelector('button')
      ?.focus({ preventScroll: true });
  }
};
const openAt = async key => {
  open.value = true;
  await nextTick();
  accordion.value?.openAt(key);
};
defineExpose({ openAt });
</script>

<template>
  <MenuPopover
    v-if="!isSheet"
    ref="popover"
    v-model:open="open"
    chat-menu
    align="start"
    :label="$t('LIST_TOOLBAR.FILTERS')"
    panel-class="!w-80 !max-w-[calc(100vw-1rem)] !p-0"
    :max-height="640"
  >
    <template #trigger>
      <Button
        ref="trigger"
        intent="secondary"
        size="sm"
        icon="i-lucide-list-filter"
        :label="$t('LIST_TOOLBAR.FILTERS')"
        aria-haspopup="dialog"
        :aria-expanded="open"
        data-testid="list-filters-button"
        @click="toggle"
      />
    </template>
    <template #content>
      <ListFilterAccordion
        ref="accordion"
        :filters="filters"
        :result-label="resultLabel"
        @change="(...args) => emit('change', ...args)"
        @clear="emit('clear')"
        @close="close"
      />
    </template>
  </MenuPopover>
  <template v-else>
    <Button
      ref="trigger"
      intent="secondary"
      size="sm"
      icon="i-lucide-list-filter"
      :label="
        count
          ? `${$t('LIST_TOOLBAR.FILTERS')} (${count})`
          : $t('LIST_TOOLBAR.FILTERS')
      "
      aria-haspopup="dialog"
      :aria-expanded="open"
      data-testid="list-filters-button"
      @click="toggle"
    />
    <Teleport to="body">
      <dialog
        v-if="open"
        ref="dialog"
        :aria-label="$t('LIST_TOOLBAR.FILTERS')"
        class="fixed inset-0 z-[10050] m-0 flex h-full max-h-none w-full max-w-none items-end border-0 bg-n-alpha-black1 p-0 backdrop-blur-sm"
        data-responsive-filter-sheet
        @click.self="close"
        @cancel.prevent="close"
      >
        <div
          class="flex max-h-[calc(100dvh-2rem)] w-full flex-col overflow-hidden rounded-t-xl bg-n-solid-2 pb-[env(safe-area-inset-bottom)] shadow-lg"
        >
          <ListFilterAccordion
            ref="accordion"
            :filters="filters"
            :result-label="resultLabel"
            @change="(...args) => emit('change', ...args)"
            @clear="emit('clear')"
            @close="close"
          />
        </div>
      </dialog>
    </Teleport>
  </template>
</template>
