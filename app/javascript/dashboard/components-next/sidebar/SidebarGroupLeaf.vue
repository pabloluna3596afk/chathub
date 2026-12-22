<script setup>
import { isVNode, computed } from 'vue';
import Icon from 'next/icon/Icon.vue';
import SidebarUpgradeBadge from './SidebarUpgradeBadge.vue';
import {
  SIDEBAR_FOCUS,
  SIDEBAR_ROW,
  SIDEBAR_ICON,
  CRM_RAISED_SURFACE,
} from './sidebarStyles';
import { CHAT_ACTION_TOOLTIP_CLASS } from 'dashboard/helper/chatActionTooltip';
import Policy from 'dashboard/components/policy.vue';
import { useSidebarContext } from './provider';
import SidebarUnreadBadge from './SidebarUnreadBadge.vue';

const props = defineProps({
  label: { type: String, required: true },
  to: { type: [String, Object], required: true },
  icon: { type: [String, Object], default: null },
  active: { type: Boolean, default: false },
  component: { type: Function, default: null },
  showUpgrade: { type: Boolean, default: false },
  badgeCount: { type: [Number, String], default: 0 },
  badgeTone: {
    type: String,
    default: 'default',
  },
});

const { resolvePermissions, resolveFeatureFlag, showUpgradeText } =
  useSidebarContext();

const shouldRenderComponent = computed(() => {
  return typeof props.component === 'function' || isVNode(props.component);
});
</script>

<template>
  <Policy
    :permissions="resolvePermissions(to)"
    :feature-flag="resolveFeatureFlag(to)"
    :bypass-feature-flag="showUpgrade"
    as="li"
    class="relative min-w-0 list-none"
  >
    <component
      :is="to ? 'router-link' : 'div'"
      v-tooltip="{ content: label, popperClass: CHAT_ACTION_TOOLTIP_CLASS }"
      :to="to"
      :title="showUpgrade && !showUpgradeText ? $t('SIDEBAR.UPGRADE') : label"
      class="group"
      :aria-current="active ? 'page' : undefined"
      :class="[
        SIDEBAR_FOCUS,
        SIDEBAR_ROW,
        active && CRM_RAISED_SURFACE,
        {
          'w-full text-start': showUpgrade,
          '!text-crm-menu-strong dark:!text-crm-menu-strong-dark font-medium active [&>span:first-child]:text-n-brand':
            active,
        },
      ]"
    >
      <component
        :is="component"
        v-if="shouldRenderComponent"
        v-bind="{ label, icon, active, badgeCount, badgeTone }"
      />
      <template v-else>
        <span
          v-if="icon"
          :class="SIDEBAR_ICON"
          class="grid place-content-center"
        >
          <Icon :icon="icon" :class="SIDEBAR_ICON" class="inline-block" />
        </span>
        <div class="flex-1 truncate min-w-0">{{ label }}</div>
        <SidebarUpgradeBadge v-if="showUpgrade" :show-text="showUpgradeText" />
        <SidebarUnreadBadge :count="badgeCount" :tone="badgeTone" />
      </template>
    </component>
  </Policy>
</template>
