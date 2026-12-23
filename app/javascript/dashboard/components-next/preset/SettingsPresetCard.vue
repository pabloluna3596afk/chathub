<script setup>
import { computed, ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import Button from 'next/button/Button.vue';
import Icon from 'next/icon/Icon.vue';
import PresetResourcePreview from './PresetResourcePreview.vue';
import { useResizeObserver } from '@vueuse/core';
import {
  CRM_COUNTER_SURFACE,
  CRM_CONTROL_SQUARE,
  CRM_RAISED_SURFACE,
} from 'dashboard/helper/crmSurface';
import { CHAT_ACTION_TOOLTIP_CLASS } from 'dashboard/helper/chatActionTooltip';

const props = defineProps({
  item: { type: Object, required: true },
  area: { type: String, required: true },
  selected: { type: Boolean, default: false },
});
const emit = defineEmits(['apply']);
const { t } = useI18n();
const expanded = ref(false);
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
const detailsId = computed(
  () => `preset-details-${props.area}-${props.item.id}`
);
</script>

<template>
  <article
    class="min-w-0 rounded-md"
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
        :aria-label="`${item.actionLabel}: ${item.title}`"
        :aria-pressed="selected"
        @click="emit('apply')"
      >
        <Icon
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
            {{ item.title }}
          </span>
          <span
            ref="descriptionRef"
            class="truncate text-xs font-normal leading-[0.875rem] text-crm-menu-text dark:text-crm-menu-text-dark"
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
            selected
              ? 'border-n-blue-11 text-n-blue-11'
              : 'border-crm-menu-border dark:border-crm-menu-border-dark'
          "
          aria-hidden="true"
        >
          <Icon v-if="selected" icon="i-lucide-check" class="size-3.5" />
        </span>
      </Button>
      <Button
        v-tooltip="{
          content: t('SETTINGS_PRESETS.DETAILS', { name: item.title }),
          placement: 'bottom',
          container: 'dialog[open]',
          popperClass: CHAT_ACTION_TOOLTIP_CLASS,
        }"
        type="button"
        intent="tertiary"
        icon="i-lucide-chevron-down"
        class="me-1 shrink-0 !rounded-md !text-crm-menu-text dark:!text-crm-menu-text-dark [&>span]:!size-[0.9375rem]"
        :class="[CRM_CONTROL_SQUARE, { 'rotate-180': expanded }]"
        :aria-label="t('SETTINGS_PRESETS.DETAILS', { name: item.title })"
        :aria-expanded="expanded"
        :aria-controls="detailsId"
        @click="expanded = !expanded"
      />
    </div>
    <div
      v-if="expanded"
      :id="detailsId"
      class="space-y-2 border-t border-crm-menu-group-line p-2.5 dark:border-crm-menu-group-line-dark"
    >
      <p
        class="m-0 text-[0.8125rem] leading-4 text-crm-menu-text dark:text-crm-menu-text-dark"
      >
        {{ item.description }}
      </p>
      <p
        v-if="area === 'macros'"
        class="m-0 text-xs text-crm-menu-text dark:text-crm-menu-text-dark"
      >
        {{ t('SETTINGS_PRESETS.DEPENDENCY') }}
      </p>
      <PresetResourcePreview
        v-for="resource in item.resources"
        :key="`${resource.kind}:${resource.key}`"
        :resource="resource"
      />
    </div>
  </article>
</template>
