<script setup>
import { computed, ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import Button from 'next/button/Button.vue';
import Icon from 'next/icon/Icon.vue';
import PresetResourcePreview from './PresetResourcePreview.vue';
import { useResizeObserver } from '@vueuse/core';
import {
  CRM_COUNTER_SURFACE,
  CRM_RAISED_SURFACE,
} from 'dashboard/helper/crmSurface';
import { hasDetails } from './presetFields';
import { CHAT_ACTION_TOOLTIP_CLASS } from 'dashboard/helper/chatActionTooltip';

const props = defineProps({
  item: { type: Object, required: true },
  area: { type: String, required: true },
  selected: { type: Boolean, default: false },
});
const emit = defineEmits(['apply']);
const { t } = useI18n();
const expanded = ref(false);
// Replies and macros open with their full text, so the cut line above goes away.
const detailRepeatsDescription = computed(() =>
  ['canned_responses', 'macros'].includes(props.area)
);
const titleRef = ref(null);
const descriptionRef = ref(null);
const truncatedText = ref('');
const updateTruncatedText = () => {
  truncatedText.value = [titleRef.value, descriptionRef.value]
    .filter(element => element && element.scrollWidth > element.clientWidth)
    .map(element => element.textContent.trim())
    .join('\n');
};
useResizeObserver([titleRef, descriptionRef], updateTruncatedText);
watch(() => props.item, updateTruncatedText, { flush: 'post' });
const GROUP_ICONS = {
  store: 'i-lucide-shopping-bag',
  appointments: 'i-lucide-calendar',
  food: 'i-lucide-utensils',
  services: 'i-lucide-briefcase',
};
const name = computed(() => props.item.display_name || props.item.title);
const showDetails = computed(() => hasDetails(props.item, props.area, t));
const detailsId = computed(
  () => `preset-details-${props.area}-${props.item.id}`
);
</script>

<template>
  <article
    class="min-w-0 self-start rounded-md"
    :class="selected ? CRM_RAISED_SURFACE : 'hover:bg-n-alpha-black2'"
    :data-testid="`preset-${item.id}`"
  >
    <div class="flex min-w-0 items-center">
      <Button
        v-tooltip="{
          content: truncatedText,
          disabled: !truncatedText,
          placement: 'bottom',
          container: 'dialog[open]',
          popperClass: CHAT_ACTION_TOOLTIP_CLASS,
        }"
        type="button"
        intent="tertiary"
        justify="start"
        class="!h-auto min-h-11 flex-1 !gap-2 !rounded-md !px-2.5 !py-1.5 text-start disabled:!cursor-default disabled:!opacity-100"
        :disabled="item.disabled"
        :aria-label="`${item.actionLabel}: ${name}`"
        :aria-pressed="selected"
        @click="emit('apply')"
      >
        <svg
          v-if="area === 'labels'"
          viewBox="0 0 16 16"
          class="size-[0.9375rem] shrink-0"
          aria-hidden="true"
        >
          <rect
            x="2"
            y="2"
            width="12"
            height="12"
            rx="3"
            :fill="item.resources[0].attributes.color"
          />
        </svg>
        <Icon
          v-else
          :icon="GROUP_ICONS[item.group]"
          class="size-[0.9375rem] shrink-0"
          :class="
            selected
              ? 'text-n-brand'
              : 'text-crm-menu-text dark:text-crm-menu-text-dark'
          "
        />
        <span class="grid min-w-0 flex-1 gap-0.5">
          <span
            ref="titleRef"
            class="truncate text-[0.8125rem] !font-medium leading-4"
            :class="
              selected
                ? 'text-crm-menu-strong dark:text-crm-menu-strong-dark'
                : 'text-crm-menu-text dark:text-crm-menu-text-dark'
            "
          >
            {{ name }}
          </span>
          <span
            v-if="!(expanded && detailRepeatsDescription)"
            ref="descriptionRef"
            class="text-xs font-normal leading-[0.875rem] text-crm-menu-text dark:text-crm-menu-text-dark"
            :class="expanded ? 'whitespace-normal' : 'truncate'"
          >
            {{ item.description }}
          </span>
        </span>
        <span
          v-if="item.installed"
          class="shrink-0"
          :class="CRM_COUNTER_SURFACE"
        >
          {{ t('SETTINGS_PRESETS.INSTALLED') }}
        </span>
        <span
          v-else
          class="flex size-4 shrink-0 items-center justify-center rounded border"
          :class="
            selected ? 'border-n-blue-11 text-n-blue-11' : 'border-n-slate-7'
          "
          aria-hidden="true"
        >
          <Icon v-if="selected" icon="i-lucide-check" class="size-3.5" />
        </span>
      </Button>
      <Button
        v-if="showDetails"
        v-tooltip="{
          content: t('SETTINGS_PRESETS.DETAILS', { name }),
          placement: 'bottom',
          container: 'dialog[open]',
          popperClass: CHAT_ACTION_TOOLTIP_CLASS,
        }"
        type="button"
        intent="tertiary"
        icon="i-lucide-chevron-down"
        class="me-1 shrink-0 text-n-ink-2"
        :class="{ 'rotate-180': expanded }"
        :aria-label="t('SETTINGS_PRESETS.DETAILS', { name })"
        :aria-expanded="expanded"
        :aria-controls="detailsId"
        @click="expanded = !expanded"
      />
    </div>
    <div
      v-if="expanded && showDetails"
      :id="detailsId"
      class="grid gap-2 pb-2.5 pe-2.5 ps-[2.0625rem] pt-0.5"
    >
      <p v-if="area === 'macros'" class="m-0 text-xs leading-4 text-n-ink-2">
        {{ t('SETTINGS_PRESETS.DEPENDENCY') }}
      </p>
      <PresetResourcePreview
        v-for="resource in item.resources"
        :key="`${resource.kind}:${resource.key}`"
        :resource="resource"
        :show-name="item.resources.length > 1"
      />
    </div>
  </article>
</template>
