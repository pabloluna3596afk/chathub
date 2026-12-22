<script setup>
import { computed, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import Button from 'next/button/Button.vue';
import Icon from 'next/icon/Icon.vue';
import PresetResourcePreview from './PresetResourcePreview.vue';

const props = defineProps({
  item: { type: Object, required: true },
  area: { type: String, required: true },
  selected: { type: Boolean, default: false },
});
const emit = defineEmits(['apply']);
const { t } = useI18n();
const expanded = ref(false);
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
    class="min-w-0 rounded-lg border"
    :class="selected ? 'border-n-blue-9 bg-n-blue-2' : 'border-n-weak'"
    :data-testid="`preset-${item.id}`"
  >
    <div class="flex min-w-0 items-center">
      <Button
        type="button"
        intent="tertiary"
        justify="start"
        class="!h-auto min-h-16 flex-1 gap-3 !rounded-e-none !px-3 !py-3 text-start disabled:!cursor-default disabled:!opacity-100 sm:min-h-[4.75rem]"
        :disabled="item.disabled"
        :aria-label="`${item.actionLabel}: ${item.title}`"
        :aria-pressed="selected"
        @click="emit('apply')"
      >
        <Icon
          :icon="GROUP_ICONS[item.group]"
          class="size-5 shrink-0 text-n-slate-11"
        />
        <span class="grid min-w-0 flex-1 gap-1">
          <span class="truncate text-sm font-medium text-n-slate-12">
            {{ item.title }}
          </span>
          <span class="truncate text-xs font-normal text-n-slate-11">
            {{ item.description }}
          </span>
        </span>
        <span
          v-if="item.installed"
          class="shrink-0 rounded bg-n-alpha-2 px-2 py-1 text-xs text-n-slate-12"
        >
          {{ t('SETTINGS_PRESETS.INSTALLED') }}
        </span>
        <span
          v-else
          class="flex size-5 shrink-0 items-center justify-center rounded-full border"
          :class="
            selected ? 'border-n-blue-11 text-n-blue-11' : 'border-n-slate-9'
          "
          aria-hidden="true"
        >
          <Icon v-if="selected" icon="i-lucide-check" class="size-3.5" />
        </span>
      </Button>
      <Button
        type="button"
        intent="tertiary"
        icon="i-lucide-chevron-down"
        class="me-1 min-h-11 min-w-11 shrink-0"
        :class="{ 'rotate-180': expanded }"
        :aria-label="t('SETTINGS_PRESETS.DETAILS', { name: item.title })"
        :aria-expanded="expanded"
        :aria-controls="detailsId"
        @click="expanded = !expanded"
      />
    </div>
    <div
      v-if="expanded"
      :id="detailsId"
      class="space-y-3 border-t border-n-weak p-3"
    >
      <p class="m-0 text-sm text-n-slate-11">{{ item.description }}</p>
      <p v-if="area === 'macros'" class="m-0 text-xs text-n-slate-11">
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
