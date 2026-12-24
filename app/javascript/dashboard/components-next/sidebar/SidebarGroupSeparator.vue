<script setup>
import { SIDEBAR_FOCUS } from './sidebarStyles';
import SidebarSortMenu from './SidebarSortMenu.vue';
defineProps({
  collapsible: { type: Boolean, default: false },
  isExpanded: { type: Boolean, default: true },
  label: { type: String, default: '' },
  sortOptions: { type: Array, default: () => [] },
  activeSort: { type: String, default: '' },
});
const emit = defineEmits(['toggle', 'update-sort']);
</script>

<template>
  <div class="flex min-w-0 items-center">
    <component
      :is="collapsible ? 'button' : 'div'"
      :type="collapsible ? 'button' : undefined"
      :aria-expanded="collapsible ? isExpanded : undefined"
      :class="[
        SIDEBAR_FOCUS,
        collapsible
          ? 'min-h-11 [@media(hover:none)]:!min-h-11 md:min-h-[1.375rem]'
          : 'mt-1 min-h-[1.375rem] cursor-default',
      ]"
      class="flex min-w-0 flex-1 items-center gap-1 rounded-md px-2.5 text-xs text-crm-menu-muted dark:text-crm-menu-muted-dark"
      @click.stop="collapsible && emit('toggle')"
    >
      <span class="truncate">{{ label }}</span>
      <span
        v-if="collapsible"
        class="size-3 shrink-0"
        :class="
          isExpanded
            ? 'i-lucide-chevron-down'
            : 'i-lucide-chevron-right rtl:rotate-180'
        "
        aria-hidden="true"
      />
    </component>
    <SidebarSortMenu
      v-if="sortOptions.length && isExpanded"
      :active-sort="activeSort"
      :options="sortOptions"
      @sort="sortBy => emit('update-sort', sortBy)"
    />
  </div>
</template>
