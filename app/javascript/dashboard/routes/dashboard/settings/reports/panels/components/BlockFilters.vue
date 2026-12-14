<script setup>
import { computed } from 'vue';
import { BLOCK_PERIODS, withChannel } from '../panelBlocks';
import Button from 'dashboard/components-next/button/Button.vue';
const props = defineProps({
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
  <div class="flex flex-wrap items-center gap-2 text-xs text-n-slate-11">
    <span>{{ $t('PANEL_BLOCKS.PERIOD') }}</span>
    <Button
      v-for="period in BLOCK_PERIODS"
      :key="period"
      size="xs"
      :intent="modelValue.date_preset === period ? 'primary' : 'secondary'"
      :label="$t(`PANEL_BLOCKS.PERIODS.${period}`)"
      :aria-pressed="modelValue.date_preset === period"
      @click="
        update({ date_preset: period, custom_since: null, custom_until: null })
      "
    />
    <span
      v-if="!BLOCK_PERIODS.includes(modelValue.date_preset)"
      class="rounded bg-n-alpha-2 px-2 py-1"
      >{{ $t('PANEL_BLOCKS.SAVED_PERIOD') }}</span
    >
    <span>{{ $t('PANEL_BLOCKS.CHANNEL') }}</span>
    <Button
      v-for="channel in channels"
      :key="channel.value"
      size="xs"
      :intent="currentChannel === channel.value ? 'primary' : 'secondary'"
      :label="channel.label"
      :aria-pressed="currentChannel === channel.value"
      @click="chooseChannel(channel)"
    />
    <span v-if="currentChannel === 'saved'">{{
      $t('PANEL_BLOCKS.SAVED_CHANNEL')
    }}</span>
  </div>
</template>
