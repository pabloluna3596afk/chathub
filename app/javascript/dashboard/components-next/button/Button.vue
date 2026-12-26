<script setup>
import { computed, inject, useSlots, useAttrs } from 'vue';

import Spinner from 'dashboard/components-next/spinner/Spinner.vue';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import {
  VARIANT_OPTIONS,
  COLOR_OPTIONS,
  INTENT_OPTIONS,
  INTENT_STYLES,
  JUSTIFY_OPTIONS,
  SIZE_OPTIONS,
  EXCLUDED_ATTRS,
} from './constants.js';

const props = defineProps({
  label: { type: [String, Number], default: '' },
  variant: {
    type: String,
    default: null,
    validator: value => VARIANT_OPTIONS.includes(value) || value === null,
  },
  color: {
    type: String,
    default: null,
    validator: value => COLOR_OPTIONS.includes(value) || value === null,
  },
  intent: {
    type: String,
    default: null,
    validator: value => INTENT_OPTIONS.includes(value) || value === null,
  },
  size: {
    type: String,
    default: null,
    validator: value => SIZE_OPTIONS.includes(value) || value === null,
  },
  justify: {
    type: String,
    default: null,
    validator: value => JUSTIFY_OPTIONS.includes(value) || value === null,
  },
  icon: { type: [String, Object, Function], default: '' },
  trailingIcon: { type: Boolean, default: false },
  isLoading: { type: Boolean, default: false },
  noAnimation: { type: Boolean, default: false },
});

const largeTouchTargets = inject('largeTouchTargets', false);
const slots = useSlots();
const attrs = useAttrs();
const intentStyle = computed(() =>
  INTENT_OPTIONS.includes(props.intent) ? INTENT_STYLES[props.intent] : null
);
const hasStyleOverride = computed(() => {
  const legacyStyleAttrs = [...VARIANT_OPTIONS, ...COLOR_OPTIONS];
  return Boolean(
    props.variant ||
      props.color ||
      legacyStyleAttrs.some(name => attrs[name] || attrs[name] === '')
  );
});

defineOptions({
  inheritAttrs: false,
});

const filteredAttrs = computed(() => {
  const standardAttrs = {};

  Object.entries(attrs)
    .filter(([key]) => !EXCLUDED_ATTRS.includes(key))
    .forEach(([key, value]) => {
      standardAttrs[key] = value;
    });

  return standardAttrs;
});

const computedVariant = computed(() => {
  if (props.variant) return props.variant;
  // The useAttrs method returns attributes values an empty string (not boolean value as in props).
  if (attrs.solid || attrs.solid === '') return 'solid';
  if (attrs.outline || attrs.outline === '') return 'outline';
  if (attrs.faded || attrs.faded === '') return 'faded';
  if (attrs.link || attrs.link === '') return 'link';
  if (attrs.ghost || attrs.ghost === '') return 'ghost';
  if (intentStyle.value && !hasStyleOverride.value)
    return intentStyle.value.variant;
  return 'solid'; // Default variant
});

const computedColor = computed(() => {
  if (props.color) return props.color;
  if (attrs.blue || attrs.blue === '') return 'blue';
  if (attrs.ruby || attrs.ruby === '') return 'ruby';
  if (attrs.amber || attrs.amber === '') return 'amber';
  if (attrs.slate || attrs.slate === '') return 'slate';
  if (attrs.teal || attrs.teal === '') return 'teal';
  if (intentStyle.value && !hasStyleOverride.value)
    return intentStyle.value.color;
  return 'blue'; // Default color
});

const computedSize = computed(() => {
  if (props.size) return props.size;
  if (attrs.xs || attrs.xs === '') return 'xs';
  if (attrs.sm || attrs.sm === '') return 'sm';
  if (attrs.md || attrs.md === '') return 'md';
  if (attrs.lg || attrs.lg === '') return 'lg';
  return 'md';
});

const computedJustify = computed(() => {
  if (props.justify) return props.justify;
  if (attrs.start || attrs.start === '') return 'start';
  if (attrs.center || attrs.center === '') return 'center';
  if (attrs.end || attrs.end === '') return 'end';

  return 'center';
});

// On touch screens every button gets a 40 px tap area (an invisible layer centred
// on it), so a size fixed by the consumer or xs stays as drawn and only grows the hit area.
// Links are left out: inside running text the layer would cover the lines around them.
const TOUCH_AREA =
  "[@media(hover:none)]:[&:not(.absolute):not(.fixed):not(.sticky)]:relative [@media(hover:none)]:before:absolute [@media(hover:none)]:before:content-[''] [@media(hover:none)]:before:left-1/2 [@media(hover:none)]:before:top-1/2 [@media(hover:none)]:before:-translate-x-1/2 [@media(hover:none)]:before:-translate-y-1/2 [@media(hover:none)]:before:[width:max(100%,2.5rem)] [@media(hover:none)]:before:[height:max(100%,2.5rem)]";

// xs buttons usually sit 4 px apart: a wider layer would take the neighbour's taps.
const TOUCH_AREA_XS =
  "[@media(hover:none)]:[&:not(.absolute):not(.fixed):not(.sticky)]:relative [@media(hover:none)]:before:absolute [@media(hover:none)]:before:content-[''] [@media(hover:none)]:before:left-1/2 [@media(hover:none)]:before:top-1/2 [@media(hover:none)]:before:-translate-x-1/2 [@media(hover:none)]:before:-translate-y-1/2 [@media(hover:none)]:before:[width:max(100%,1.75rem)] [@media(hover:none)]:before:[height:max(100%,2.5rem)]";

const STYLE_CONFIG = {
  colors: {
    blue: {
      solid:
        'bg-ctl-primary text-white shadow-ctl-primary hover:enabled:bg-ctl-primary-hover focus-visible:bg-ctl-primary-hover outline-transparent',
      faded:
        'bg-n-brand/10 text-n-blue-11 hover:enabled:bg-n-brand/20 focus-visible:bg-n-brand/20 outline-transparent',
      outline: 'text-n-blue-11 outline-n-brand',
      ghost:
        'text-n-blue-11 hover:enabled:bg-n-alpha-2 focus-visible:bg-n-alpha-2 outline-transparent',
      link: 'ui-link-button-blue text-n-blue-11 hover:enabled:text-n-blue-12 focus-visible:text-n-blue-12 outline-transparent',
    },
    ruby: {
      solid:
        'bg-n-ruby-9 text-white hover:enabled:bg-n-ruby-10 focus-visible:bg-n-ruby-10 outline-transparent',
      faded:
        'bg-n-ruby-9/10 text-n-ruby-11 hover:enabled:bg-n-ruby-9/20 focus-visible:bg-n-ruby-9/20 outline-transparent',
      outline:
        'text-n-ruby-11 hover:enabled:bg-n-ruby-9/10 focus-visible:bg-n-ruby-9/10 outline-n-ruby-8',
      ghost:
        'text-n-ruby-11 hover:enabled:bg-n-alpha-2 focus-visible:bg-n-alpha-2 outline-transparent',
      link: 'text-n-ruby-11 hover:enabled:brightness-95 focus-visible:brightness-95 dark:hover:enabled:brightness-110 dark:focus-visible:brightness-110 outline-transparent',
    },
    amber: {
      solid:
        'bg-n-amber-9 text-n-amber-12 dark:text-n-amber-3 hover:enabled:bg-n-amber-10 focus-visible:bg-n-amber-10 outline-transparent',
      faded:
        'bg-n-amber-9/10 text-n-slate-12 hover:enabled:bg-n-amber-9/20 focus-visible:bg-n-amber-9/20 outline-transparent',
      outline:
        'text-n-amber-11 hover:enabled:bg-n-amber-9/10 focus-visible:bg-n-amber-9/10 outline-n-amber-9',
      link: 'text-n-amber-11 dark:text-n-amber-9 hover:enabled:brightness-95 focus-visible:brightness-95 dark:hover:enabled:brightness-110 dark:focus-visible:brightness-110 outline-transparent',
      ghost:
        'text-n-amber-12 dark:text-n-amber-9 hover:enabled:bg-n-alpha-2 focus-visible:bg-n-alpha-2 outline-transparent',
    },
    slate: {
      solid:
        'bg-ctl-raised shadow-ctl-raised text-n-ink hover:enabled:bg-ctl-raised-hover focus-visible:bg-ctl-raised-hover outline-transparent',
      faded:
        'bg-ctl-raised shadow-ctl-raised text-n-ink hover:enabled:bg-ctl-raised-hover focus-visible:bg-ctl-raised-hover outline-transparent',
      outline:
        'bg-ctl-raised shadow-ctl-raised text-n-ink-2 hover:enabled:text-n-ink hover:enabled:bg-ctl-raised-hover focus-visible:bg-ctl-raised-hover outline-transparent',
      link: 'text-n-ink-2 hover:enabled:text-n-ink focus-visible:text-n-ink hover:enabled:brightness-95 focus-visible:brightness-95 dark:hover:enabled:brightness-110 dark:focus-visible:brightness-110 outline-transparent',
      ghost:
        'text-n-ink hover:enabled:bg-n-hover focus-visible:bg-n-hover outline-transparent',
    },
    teal: {
      solid:
        'bg-n-teal-11 dark:bg-n-teal-9 text-white hover:enabled:bg-n-teal-11 focus-visible:bg-n-teal-11 dark:hover:enabled:bg-n-teal-10 dark:focus-visible:bg-n-teal-10 outline-transparent',
      faded:
        'bg-n-teal-9/10 text-n-teal-12 dark:text-n-teal-11 hover:enabled:bg-n-teal-9/20 focus-visible:bg-n-teal-9/20 outline-transparent',
      outline:
        'text-n-teal-12 dark:text-n-teal-11 hover:enabled:bg-n-teal-9/10 focus-visible:bg-n-teal-9/10 outline-n-teal-9',
      link: 'text-n-teal-11 dark:text-n-teal-9 hover:enabled:brightness-95 focus-visible:brightness-95 dark:hover:enabled:brightness-110 dark:focus-visible:brightness-110 outline-transparent',
      ghost:
        'text-n-teal-12 dark:text-n-teal-9 hover:enabled:bg-n-alpha-2 focus-visible:bg-n-alpha-2 outline-transparent',
    },
  },
  sizes: {
    regular: {
      xs: 'h-ctl-xs px-2',
      sm: 'h-ctl px-2.5',
      md: 'h-ctl px-3',
      lg: 'h-ctl-lg px-4',
    },
    iconOnly: {
      xs: 'h-ctl-xs w-ctl-xs p-0',
      sm: 'h-ctl w-ctl p-0',
      md: 'h-ctl w-ctl p-0',
      lg: 'h-ctl-lg w-ctl-lg p-0',
    },
    link: {
      xs: 'p-0',
      sm: 'p-0',
      md: 'p-0',
      lg: 'p-0',
    },
  },
  fontSize: {
    xs: 'text-xs',
    sm: 'text-ctl',
    md: 'text-ctl',
    lg: 'text-sm',
  },
  iconSize: {
    xs: 'text-xs',
    sm: 'text-sm',
    md: 'text-sm',
    lg: 'text-base',
  },
  clickAnimation: {
    xs: 'active:enabled:scale-[0.97]',
    sm: 'active:enabled:scale-[0.97]',
    md: 'active:enabled:scale-[0.98]',
    lg: 'active:enabled:scale-[0.98]',
  },
  justify: {
    start: 'justify-start',
    center: 'justify-center',
    end: 'justify-end',
    between: 'justify-between',
  },
  base: 'focus-visible:ring-2 focus-visible:ring-n-blue-11 focus-visible:ring-offset-2 focus-visible:ring-offset-n-surface-1 inline-flex items-center min-w-0 gap-2 transition-all duration-100 ease-out border-0 rounded-ctl outline-1 outline disabled:opacity-50 disabled:cursor-not-allowed',
  touchArea: TOUCH_AREA,
  touchAreaXs: TOUCH_AREA_XS,
  touchTarget: '[@media(hover:none)]:min-h-11 [@media(hover:none)]:min-w-11',
};

const variantClasses = computed(() => {
  const variantMap = {
    ghost: `${STYLE_CONFIG.colors[computedColor.value].ghost}`,
    link: `${STYLE_CONFIG.colors[computedColor.value].link} ui-link-button p-0 font-medium no-underline`,
    outline: STYLE_CONFIG.colors[computedColor.value].outline,
    faded: STYLE_CONFIG.colors[computedColor.value].faded,
    solid: STYLE_CONFIG.colors[computedColor.value].solid,
  };

  return variantMap[computedVariant.value];
});

const isIconOnly = computed(() => !props.label && !slots.default);
const isLink = computed(() => computedVariant.value === 'link');
// Primary actions weigh 500; secondary ones stay at 400.
const isPrimary = computed(
  () => computedVariant.value === 'solid' && computedColor.value !== 'slate'
);

// Deleting is always grey at rest and red on hover, in any variant.
const isDelete = computed(
  () =>
    isIconOnly.value &&
    computedColor.value === 'slate' &&
    /^i-(lucide-trash|woot-bin)/.test(props.icon)
);

// Icon-only buttons draw 14 px; arrows and buttons with text keep their scale.
// Raised grey variants look alike, so the chosen or open one is marked here:
// consumers only have to say it through aria-pressed, aria-checked or aria-expanded.
const isSelected = computed(
  () =>
    computedColor.value === 'slate' &&
    !['link', 'ghost'].includes(computedVariant.value) &&
    ['aria-pressed', 'aria-checked', 'aria-expanded'].some(name =>
      [true, 'true'].includes(attrs[name])
    )
);

const iconSize = computed(() => {
  const isArrow = /^i-lucide-chevron-/.test(props.icon);
  return isIconOnly.value && computedSize.value === 'xs' && !isArrow
    ? STYLE_CONFIG.iconSize.sm
    : STYLE_CONFIG.iconSize[computedSize.value];
});

const buttonClasses = computed(() => {
  const sizeConfig = isIconOnly.value ? 'iconOnly' : 'regular';
  const classes = [
    variantClasses.value,
    computedVariant.value !== 'link' &&
      STYLE_CONFIG.sizes[sizeConfig][computedSize.value],
  ].filter(Boolean);

  return classes.join(' ');
});

const linkButtonClasses = computed(() => {
  const classes = [
    variantClasses.value,
    STYLE_CONFIG.sizes.link[computedSize.value],
  ].filter(Boolean);

  return classes.join(' ');
});

const animationClasses = computed(() => {
  return props.noAnimation
    ? ''
    : STYLE_CONFIG.clickAnimation[computedSize.value];
});
</script>

<template>
  <button
    v-bind="filteredAttrs"
    :class="{
      [STYLE_CONFIG.base]: true,
      [STYLE_CONFIG.touchArea]: !isLink && computedSize !== 'xs',
      [STYLE_CONFIG.touchAreaXs]: !isLink && computedSize === 'xs',
      [STYLE_CONFIG.touchTarget]: largeTouchTargets,
      [isLink ? linkButtonClasses : buttonClasses]: true,
      [STYLE_CONFIG.fontSize[computedSize]]: true,
      'font-medium': isPrimary,
      'font-normal': !isPrimary && !isLink,
      'cursor-progress': isLoading,
      [animationClasses]: true,
      '!bg-n-hover-strong dark:!bg-white/20 !bg-none !text-n-ink': isSelected,
      'hover:enabled:!text-n-ruby-11 hover:enabled:!bg-n-ruby-9/10 dark:hover:enabled:!bg-n-ruby-9/20':
        isDelete,
      [STYLE_CONFIG.justify[computedJustify]]: true,
      'flex-row-reverse': trailingIcon && !isIconOnly,
    }"
  >
    <slot v-if="(icon || $slots.icon) && !isLoading" name="icon">
      <Icon :icon="icon" class="flex-shrink-0" :class="iconSize" />
    </slot>

    <Spinner v-if="isLoading" class="!size-4 flex-shrink-0" />

    <slot v-if="label || $slots.default" name="default">
      <span v-if="label" class="min-w-0 truncate">{{ label }}</span>
    </slot>
  </button>
</template>
