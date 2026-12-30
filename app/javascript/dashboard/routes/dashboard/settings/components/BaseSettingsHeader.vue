<script setup>
import { computed, useSlots } from 'vue';
import CustomBrandPolicyWrapper from 'dashboard/components/CustomBrandPolicyWrapper.vue';
import { getHelpUrlForFeature } from '../../../../helper/featureHelper';
import BackButton from '../../../../components/widgets/BackButton.vue';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import ListToolbar from 'dashboard/components-next/list-toolbar/ListToolbar.vue';

const props = defineProps({
  title: {
    type: String,
    required: true,
  },
  description: {
    type: String,
    default: '',
  },
  linkText: {
    type: String,
    default: '',
  },
  featureName: {
    type: String,
    default: '',
  },
  backButtonLabel: {
    type: String,
    default: '',
  },
  // Search and filters: see ListToolbar.
  searchPlaceholder: {
    type: String,
    default: '',
  },
  searchLabel: {
    type: String,
    default: '',
  },
  filters: {
    type: Array,
    default: () => [],
  },
  count: {
    type: Number,
    default: null,
  },
  totalCount: { type: Number, default: null },
  hasFooter: { type: Boolean, default: false },
  totalLabel: {
    type: String,
    default: '',
  },
});

defineEmits(['filterChange', 'clear']);

const slots = useSlots();

const searchQuery = defineModel('searchQuery', { type: String, default: '' });

const helpURL = getHelpUrlForFeature(props.featureName);

const hasToolbar = computed(
  () => props.searchPlaceholder || props.filters.length || slots.tabs
);
</script>

<template>
  <div class="flex flex-col items-start w-full">
    <BackButton
      v-if="backButtonLabel"
      compact
      :button-label="backButtonLabel"
      class="my-1"
    />
    <div
      v-if="title"
      class="flex items-center justify-between w-full gap-4 min-h-8 mb-2"
    >
      <slot name="title">
        <h1 class="min-w-0 break-words text-heading-1 text-n-slate-12">
          {{ title }}
        </h1>
      </slot>
      <div
        v-if="slots.actions"
        class="ms-auto flex shrink-0 items-center gap-2"
        data-testid="settings-header-actions"
      >
        <slot name="actions" />
      </div>
    </div>
    <div
      v-if="
        description || $slots.description || linkText || helpURL || $slots.meta
      "
      class="flex flex-col w-full gap-1.5 text-n-slate-11"
    >
      <p
        v-if="description || $slots.description"
        class="mb-0 line-clamp-5 sm:line-clamp-none max-w-3xl text-body-main"
      >
        <slot name="description">{{ description }}</slot>
      </p>
      <CustomBrandPolicyWrapper :show-on-custom-branded-instance="false">
        <a
          v-if="helpURL && linkText"
          :href="helpURL"
          target="_blank"
          rel="noopener noreferrer"
          class="items-center hidden gap-1 text-sm sm:inline-flex w-fit ui-link mb-2"
        >
          {{ linkText }}
          <Icon
            icon="i-lucide-chevron-right"
            class="flex-shrink-0 text-n-blue-11 size-4"
          />
        </a>
      </CustomBrandPolicyWrapper>
      <slot name="meta" />
    </div>
    <ListToolbar
      v-if="hasToolbar"
      v-model:search-query="searchQuery"
      :search-placeholder="searchPlaceholder"
      :search-label="searchLabel"
      :filters="filters"
      :count="count"
      :total-label="totalLabel"
      :has-footer="hasFooter"
      :total-count="totalCount"
      class="mt-3"
      @filter-change="(key, value) => $emit('filterChange', key, value)"
      @clear="$emit('clear')"
    >
      <template v-if="slots.tabs" #default><slot name="tabs" /></template>
      <template v-if="slots.filterExtra" #filterExtra>
        <slot name="filterExtra" />
      </template>
    </ListToolbar>
  </div>
</template>
