<script setup>
import { CHAT_ACTION_TOOLTIP_CLASS } from 'dashboard/helper/chatActionTooltip';
import Button from 'dashboard/components-next/button/Button.vue';
import ContactColumnMenu from './components/ContactColumnMenu.vue';
import ContactMoreActions from './components/ContactMoreActions.vue';
import ComposeConversation from 'dashboard/components-next/NewConversation/ComposeConversation.vue';

defineProps({
  buttonLabel: { type: String, default: '' },
  isSegmentsView: { type: Boolean, default: false },
  hasActiveFilters: { type: Boolean, default: false },
  isLabelView: { type: Boolean, default: false },
  isActiveView: { type: Boolean, default: false },
});

const emit = defineEmits([
  'filter',
  'add',
  'import',
  'export',
  'createSegment',
  'deleteSegment',
]);
</script>

<template>
  <div class="flex shrink-0 items-center gap-2">
    <div class="flex items-center gap-1 sm:gap-2">
      <div v-if="!isLabelView && !isActiveView" class="relative">
        <Button
          id="toggleContactsFilterButton"
          v-tooltip="{
            content: $t('CONTACTS_LAYOUT.HEADER.ACTIONS.FILTER'),
            popperClass: CHAT_ACTION_TOOLTIP_CLASS,
            placement: 'bottom',
            triggers: ['hover', 'focus'],
          }"
          :aria-label="$t('CONTACTS_LAYOUT.HEADER.ACTIONS.FILTER')"
          :icon="isSegmentsView ? 'i-lucide-pen-line' : 'i-lucide-list-filter'"
          color="slate"
          size="sm"
          class="relative w-8"
          variant="faded"
          @click="emit('filter')"
        >
          <div
            v-if="hasActiveFilters && !isSegmentsView"
            class="absolute top-0 right-0 w-2 h-2 rounded-full bg-n-brand"
          />
        </Button>
        <slot name="filter" />
      </div>
      <Button
        v-if="
          hasActiveFilters && !isSegmentsView && !isLabelView && !isActiveView
        "
        icon="i-lucide-save"
        color="slate"
        size="sm"
        variant="faded"
        @click="emit('createSegment')"
      />
      <Button
        v-if="isSegmentsView && !isLabelView && !isActiveView"
        icon="i-lucide-trash"
        color="slate"
        size="sm"
        variant="faded"
        @click="emit('deleteSegment')"
      />
      <ContactColumnMenu />
      <ContactMoreActions
        @add="emit('add')"
        @import="emit('import')"
        @export="emit('export')"
      />
    </div>
    <div class="hidden sm:block w-px h-4 bg-n-strong" />
    <ComposeConversation>
      <template #trigger>
        <Button :label="buttonLabel" size="sm" />
      </template>
    </ComposeConversation>
  </div>
</template>
