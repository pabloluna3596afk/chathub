<script>
import BaseIcon from './Icon.vue';
import icons from './dashboard-icons.json';

// Fluent names still requested by older views, drawn with the Lucide set.
const LUCIDE_ICONS = {
  alert: 'i-lucide-bell',
  checkmark: 'i-lucide-check',
  'checkmark-circle': 'i-lucide-circle-check',
  'chevron-down': 'i-lucide-chevron-down',
  'chevron-left': 'i-lucide-chevron-left',
  'chevron-right': 'i-lucide-chevron-right',
  dismiss: 'i-lucide-x',
  'dismiss-circle': 'i-lucide-circle-x',
  'file-upload': 'i-lucide-file-up',
  globe: 'i-lucide-globe',
  image: 'i-lucide-image',
  info: 'i-lucide-info',
  information: 'i-lucide-info',
  'lock-closed': 'i-lucide-lock-keyhole',
  'mail-inbox': 'i-lucide-inbox',
  search: 'i-lucide-search',
  wand: 'i-lucide-wand-sparkles',
  warning: 'i-lucide-triangle-alert',
};

export default {
  name: 'FluentIcon',
  components: {
    BaseIcon,
  },
  props: {
    icon: {
      type: String,
      required: true,
    },
    size: {
      type: [String, Number],
      default: '20',
    },
    type: {
      type: String,
      default: 'outline',
    },
    viewBox: {
      type: String,
      default: '0 0 24 24',
    },
    iconLib: {
      type: String,
      default: 'fluent',
    },
  },
  data() {
    return { icons };
  },
  computed: {
    lucideIcon() {
      return this.iconLib === 'fluent' && LUCIDE_ICONS[this.icon];
    },
  },
};
</script>

<template>
  <span
    v-if="lucideIcon"
    aria-hidden="true"
    class="inline-block shrink-0"
    :class="lucideIcon"
    :style="{
      width: `${parseInt(size, 10)}px`,
      height: `${parseInt(size, 10)}px`,
    }"
  />
  <BaseIcon
    v-else
    :size="size"
    :icon="icon"
    :type="type"
    :icons="icons"
    :view-box="viewBox"
    :icon-lib="iconLib"
  />
</template>
