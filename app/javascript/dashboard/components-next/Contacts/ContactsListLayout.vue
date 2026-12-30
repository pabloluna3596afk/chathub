<script setup>
import { computed } from 'vue';
import { useRoute } from 'vue-router';
import ContactsActiveFiltersPreview from './ContactsHeader/components/ContactsActiveFiltersPreview.vue';

const props = defineProps({
  headerTitle: { type: String, default: '' },
  activeSegment: { type: Object, default: null },
  hasAppliedFilters: { type: Boolean, default: false },
  isFetchingList: { type: Boolean, default: false },
});
const emit = defineEmits(['clearFilters', 'openFilter']);
const route = useRoute();
const showActiveFiltersPreview = computed(
  () =>
    (props.hasAppliedFilters ||
      route.name === 'contacts_dashboard_segments_index') &&
    !props.isFetchingList &&
    !['contacts_dashboard_labels_index', 'contacts_dashboard_active'].includes(
      route.name
    )
);
</script>

<template>
  <section class="flex h-full min-h-0 w-full flex-1 flex-col bg-n-surface-1">
    <header class="flex shrink-0 items-center justify-between gap-3 px-6 py-4">
      <h1 class="min-w-0 truncate text-heading-1 text-n-slate-12">
        {{ headerTitle }}
      </h1>
      <slot name="actions" />
    </header>
    <main class="relative flex min-h-0 flex-1 flex-col gap-2 px-6 pb-2">
      <ContactsActiveFiltersPreview
        v-if="showActiveFiltersPreview"
        :active-segment="activeSegment"
        class="shrink-0"
        @clear-filters="emit('clearFilters')"
        @open-filter="emit('openFilter')"
      />
      <slot />
    </main>
  </section>
</template>
