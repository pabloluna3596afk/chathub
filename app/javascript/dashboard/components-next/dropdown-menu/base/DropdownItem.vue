<script setup>
import { computed } from 'vue';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import { useDropdownContext } from './provider.js';
import {
  CHAT_ACTION_MENU_ROW_CLASS,
  CHAT_ACTION_MENU_NEUTRAL_CLASS,
  CHAT_ACTION_MENU_DESTRUCTIVE_CLASS,
} from 'dashboard/helper/chatActionMenu';

const props = defineProps({
  label: { type: String, default: '' },
  icon: { type: [String, Object, Function], default: '' },
  link: { type: [String, Object], default: '' },
  nativeLink: { type: Boolean, default: false },
  click: { type: Function, default: null },
  preserveOpen: { type: Boolean, default: false },
  compact: { type: Boolean, default: false },
  destructive: { type: Boolean, default: false },
});

defineOptions({
  inheritAttrs: false,
});

const { closeMenu } = useDropdownContext();

const componentIs = computed(() => {
  if (props.link) {
    if (props.nativeLink && typeof props.link === 'string') {
      return 'a';
    }

    return 'router-link';
  }
  if (props.click) return 'button';

  return 'div';
});

const triggerClick = () => {
  if (props.click) {
    props.click();
  }
  if (!props.preserveOpen) closeMenu();
};
</script>

<template>
  <li class="n-dropdown-item">
    <component
      :is="componentIs"
      v-bind="$attrs"
      :type="componentIs === 'button' ? 'button' : undefined"
      :role="compact ? 'menuitem' : undefined"
      class="reset-base border-0"
      :class="
        compact
          ? [
              CHAT_ACTION_MENU_ROW_CLASS,
              destructive
                ? CHAT_ACTION_MENU_DESTRUCTIVE_CLASS
                : CHAT_ACTION_MENU_NEUTRAL_CLASS,
              'focus-visible:outline-none [@media(hover:none)]:min-h-11',
            ]
          : [
              'flex text-left rtl:text-right items-center p-2 text-sm text-n-slate-12 w-full',
              {
                'hover:bg-n-alpha-2 rounded-lg w-full gap-3': !$slots.default,
              },
            ]
      "
      :href="componentIs === 'a' ? props.link : null"
      :to="componentIs === 'router-link' ? props.link : null"
      @click="triggerClick"
    >
      <slot>
        <slot name="icon">
          <Icon
            v-if="icon"
            :class="[
              compact ? 'size-[0.9375rem] shrink-0' : 'size-4',
              destructive ? 'text-inherit' : 'text-n-slate-11',
            ]"
            :icon="icon"
          />
        </slot>
        <slot name="label">{{ label }}</slot>
      </slot>
    </component>
  </li>
</template>
