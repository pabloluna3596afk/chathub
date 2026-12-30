<script setup>
import { computed } from 'vue';
import { useRouter } from 'vue-router';
import { useMapGetter } from 'dashboard/composables/store.js';
import Icon from 'next/icon/Icon.vue';
import BetaBadge from 'next/badge/BetaBadge.vue';
import SidebarUnreadBadge from './SidebarUnreadBadge.vue';
import {
  SIDEBAR_FOCUS,
  SIDEBAR_ROW,
  SIDEBAR_ICON,
  CRM_RAISED_SURFACE,
} from './sidebarStyles';
import { vSidebarTooltip } from './sidebarTooltip';

const props = defineProps({
  to: { type: [Object, String], default: '' },
  label: { type: String, default: '' },
  icon: { type: [String, Object], default: '' },
  expandable: { type: Boolean, default: false },
  controlsId: { type: String, default: '' },
  isExpanded: { type: Boolean, default: false },
  isActive: { type: Boolean, default: false },
  hasActiveChild: { type: Boolean, default: false },
  showBeta: { type: Boolean, default: false },
  getterKeys: { type: Object, default: () => ({}) },
  countLabel: { type: String, default: '' },
});

const emit = defineEmits(['toggle']);

const router = useRouter();
const showBadge = useMapGetter(props.getterKeys.badge);
const dynamicCount = useMapGetter(props.getterKeys.count);
const countTone = useMapGetter(props.getterKeys.countTone);

// A real link so Cmd/Ctrl-click opens it in a new tab; a plain click keeps
// the in-app toggle instead of following the href.
const href = computed(() => (props.to ? router.resolve(props.to).href : null));

const onClick = event => {
  if (event.metaKey || event.altKey || event.ctrlKey || event.shiftKey) return;
  event.preventDefault();
  emit('toggle');
};
</script>

<template>
  <component
    :is="to ? 'a' : 'div'"
    v-sidebar-tooltip="{ content: countLabel || label }"
    class="select-none"
    role="button"
    tabindex="0"
    :aria-expanded="expandable ? isExpanded : undefined"
    :aria-current="isActive && !hasActiveChild ? 'page' : undefined"
    :aria-controls="expandable ? controlsId : undefined"
    draggable="false"
    :href="href"
    :aria-label="countLabel || label"
    :class="[
      SIDEBAR_FOCUS,
      SIDEBAR_ROW,
      isActive && !hasActiveChild && CRM_RAISED_SURFACE,
      {
        '!text-crm-menu-strong dark:!text-crm-menu-strong-dark font-medium':
          isActive || isExpanded,
      },
    ]"
    @click.stop="onClick"
    @keydown.space.prevent.stop="emit('toggle')"
    @keydown.enter.prevent.stop="emit('toggle')"
  >
    <div v-if="icon" class="relative flex shrink-0 items-center gap-2">
      <Icon
        v-if="icon"
        :icon="icon"
        :class="[SIDEBAR_ICON, isActive && !hasActiveChild && 'text-n-brand']"
      />
      <span
        v-if="showBadge"
        class="size-2 -top-px ltr:-right-px rtl:-left-px bg-n-brand absolute rounded-full border border-n-solid-2"
      />
    </div>
    <div
      class="flex items-center gap-1.5 flex-grow justify-between min-w-0 flex-1"
    >
      <div class="flex items-center gap-1 min-w-0 flex-1">
        <span class="truncate">
          {{ label }}
        </span>
        <BetaBadge v-if="showBeta" />
      </div>
      <SidebarUnreadBadge
        v-if="!expandable"
        :count="dynamicCount"
        :tone="countTone || 'default'"
      />
    </div>
    <span
      v-if="expandable"
      class="size-3 shrink-0 text-crm-menu-muted dark:text-crm-menu-muted-dark"
      :class="
        isExpanded
          ? 'i-lucide-chevron-down'
          : 'i-lucide-chevron-right rtl:rotate-180'
      "
      @click.stop.prevent="emit('toggle')"
    />
  </component>
</template>
