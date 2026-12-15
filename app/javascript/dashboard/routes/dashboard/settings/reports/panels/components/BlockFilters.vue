<script setup>
import { computed } from 'vue';
import { BLOCK_PERIODS, withChannel } from '../panelBlocks';
import PanelSelect from './PanelSelect.vue';
const props = defineProps({
  compact: { type: Boolean, default: false },
  modelValue: { type: Object, required: true },
  channels: { type: Array, required: true },
});
const emit = defineEmits(['update:modelValue']);
const currentChannel = computed(() => {
  const ids =
    props.modelValue.filters?.find(
      filter => filter.attribute_key === 'inbox_id'
    )?.values || [];
  return (
    props.channels.find(
      channel => JSON.stringify(channel.ids) === JSON.stringify(ids)
    )?.value || (ids.length ? 'saved' : 'all')
  );
});
const update = changes =>
  emit('update:modelValue', { ...props.modelValue, ...changes });
const chooseChannel = channel =>
  update({
    filters: withChannel(props.modelValue.filters || [], channel.ids),
  });
</script>

<template>
  <div
    class="grid min-w-0 grid-cols-2 gap-2"
    :class="compact ? 'w-full sm:w-auto sm:min-w-[22rem]' : 'w-full'"
  >
    <PanelSelect
      :label="$t('PANEL_BLOCKS.PERIOD')"
      :hide-label="compact"
      :model-value="modelValue.date_preset"
      :placeholder="$t('PANEL_BLOCKS.SAVED_PERIOD')"
      :options="
        BLOCK_PERIODS.map(value => ({
          value,
          label:
            (compact ? $t('PANEL_BLOCKS.PERIOD') + ': ' : '') +
            $t(`PANEL_BLOCKS.PERIODS.${value}`),
        }))
      "
      @update:model-value="
        update({ date_preset: $event, custom_since: null, custom_until: null })
      "
    />
    <PanelSelect
      :label="$t('PANEL_BLOCKS.CHANNEL')"
      :hide-label="compact"
      :model-value="currentChannel"
      :placeholder="$t('PANEL_BLOCKS.SAVED_CHANNEL')"
      :options="
        channels.map(channel => ({
          value: channel.value,
          label:
            (compact ? $t('PANEL_BLOCKS.CHANNEL') + ': ' : '') + channel.label,
        }))
      "
      @update:model-value="
        chooseChannel(channels.find(channel => channel.value === $event))
      "
    />
  </div>
</template>
