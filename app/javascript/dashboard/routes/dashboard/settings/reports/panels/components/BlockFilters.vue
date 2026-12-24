<script setup>
import { computed, h } from 'vue';
import { useI18n } from 'vue-i18n';
import ComboBox from 'dashboard/components-next/combobox/ComboBox.vue';
import ChannelIcon from 'dashboard/components-next/icon/ChannelIcon.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import { BLOCK_PERIODS, withChannel, periodLabel } from '../panelBlocks';
import PanelSelect from './PanelSelect.vue';

const props = defineProps({
  compact: { type: Boolean, default: false },
  modelValue: { type: Object, required: true },
  inboxes: { type: Array, required: true },
});
const emit = defineEmits(['update:modelValue']);
const { t } = useI18n();
const selectedIds = computed(
  () =>
    props.modelValue.filters?.find(
      filter => filter.attribute_key === 'inbox_id'
    )?.values || []
);
const options = computed(() =>
  props.inboxes.map(inbox => ({
    value: inbox.id,
    label: inbox.name,
    icon: h(ChannelIcon, { inbox, variant: 'colored-line' }),
  }))
);
const selectionLabel = computed(() =>
  selectedIds.value.length
    ? t('PANEL_BLOCKS.SELECTED_INBOXES', { count: selectedIds.value.length })
    : t('PANEL_BLOCKS.ALL_INBOXES')
);
const selectedNames = computed(() =>
  options.value
    .filter(option => selectedIds.value.includes(option.value))
    .map(option => option.label)
    .join(' · ')
);
const update = changes =>
  emit('update:modelValue', { ...props.modelValue, ...changes });
</script>

<template>
  <div
    class="grid min-w-0 gap-2"
    :class="compact ? 'w-full sm:w-auto sm:min-w-[22rem]' : 'w-full'"
  >
    <div
      class="grid min-w-0 gap-2"
      :class="compact ? 'grid-cols-2' : 'sm:grid-cols-2'"
    >
      <PanelSelect
        :label="t('PANEL_BLOCKS.PERIOD')"
        :hide-label="compact"
        :model-value="modelValue.date_preset"
        :placeholder="t('PANEL_BLOCKS.SAVED_PERIOD')"
        :options="
          BLOCK_PERIODS.map(value => ({
            value,
            label: periodLabel(value, t),
          }))
        "
        @update:model-value="
          update({
            date_preset: $event,
            custom_since: null,
            custom_until: null,
          })
        "
      />
      <div class="grid min-w-0 gap-1">
        <span
          v-if="!compact"
          class="text-[0.8125rem] leading-4 font-normal text-n-slate-11"
          >{{ t('PANEL_BLOCKS.INBOXES') }}</span
        >
        <ComboBox
          :options="options"
          :model-value="selectedIds"
          :aria-label="t('PANEL_BLOCKS.INBOXES')"
          :placeholder="t('PANEL_BLOCKS.ALL_INBOXES')"
          multiple
          teleport
          chat-menu
          show-icons
          menu-min-width="17rem"
          menu-max-width="calc(100vw - 2rem)"
          @update:model-value="
            update({ filters: withChannel(modelValue.filters || [], $event) })
          "
        >
          <template #trigger="{ open, toggle }">
            <Button
              type="button"
              intent="secondary"
              size="sm"
              class="w-full"
              justify="between"
              :label="selectionLabel"
              :aria-label="t('PANEL_BLOCKS.INBOXES')"
              :aria-expanded="open"
              aria-haspopup="listbox"
              icon="i-lucide-chevron-down"
              trailing-icon
              @keydown.down.prevent="toggle"
              @keydown.up.prevent="toggle"
              @click="toggle"
            />
          </template>
        </ComboBox>
      </div>
    </div>
    <div v-if="selectedIds.length" class="flex min-w-0 items-start gap-2">
      <p
        class="m-0 min-w-0 flex-1 whitespace-normal break-words text-xs text-n-slate-11"
      >
        {{ selectedNames }}
      </p>
      <Button
        intent="tertiary"
        size="xs"
        :label="t('PANEL_BLOCKS.ALL_INBOXES')"
        @click="update({ filters: withChannel(modelValue.filters || [], []) })"
      />
    </div>
  </div>
</template>
