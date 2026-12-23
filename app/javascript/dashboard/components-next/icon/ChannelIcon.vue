<script setup>
import { computed, toRef } from 'vue';
import {
  useChannelIcon,
  useChannelBrandIcon,
  useChannelLineIcon,
} from './provider';
import Icon from 'next/icon/Icon.vue';

const props = defineProps({
  inbox: {
    type: Object,
    required: true,
  },
  // When true, render the full-color brand icon (when one exists for the
  // channel type) and fall back to the monochrome glyph otherwise.
  useBrandIcon: {
    type: Boolean,
    default: false,
  },
  variant: {
    type: String,
    default: 'monochrome',
    validator: value => ['monochrome', 'brand', 'colored-line'].includes(value),
  },
});

defineOptions({ inheritAttrs: false });

const inboxRef = toRef(props, 'inbox');

const channelIcon = useChannelIcon(inboxRef);
const brandIcon = useChannelBrandIcon(inboxRef);
const lineIcon = useChannelLineIcon(inboxRef);

const icon = computed(() => {
  if (props.variant === 'colored-line') return lineIcon.value.icon;
  return (props.useBrandIcon || props.variant === 'brand') && brandIcon.value
    ? brandIcon.value
    : channelIcon.value;
});
</script>

<template>
  <span
    class="channel-icon inline-flex"
    :class="variant === 'colored-line' && lineIcon.color"
    v-bind="$attrs"
  >
    <Icon :icon="icon" class="size-full" />
  </span>
</template>
