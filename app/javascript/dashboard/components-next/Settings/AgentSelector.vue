<script setup>
import { computed } from 'vue';
import TagInput from 'dashboard/components-next/taginput/TagInput.vue';
const props = defineProps({
  modelValue: { type: Array, required: true },
  agents: { type: Array, required: true },
});
const emit = defineEmits(['update:modelValue']);
const names = computed(() =>
  props.modelValue.map(
    id => props.agents.find(agent => agent.id === id)?.name ?? ''
  )
);
const items = computed(() =>
  props.agents
    .filter(agent => !props.modelValue.includes(agent.id))
    .map(({ id, name, thumbnail, avatar_url }) => ({
      label: name,
      value: id,
      action: 'select',
      thumbnail: { name, src: thumbnail || avatar_url || '' },
    }))
);
const add = ({ value }) => {
  if (!props.modelValue.includes(value))
    emit('update:modelValue', [...props.modelValue, value]);
};
const remove = index =>
  emit(
    'update:modelValue',
    props.modelValue.filter((id, position) => position !== index)
  );
</script>

<template>
  <div
    class="rounded-xl outline outline-1 -outline-offset-1 outline-n-weak hover:outline-n-strong px-2 py-2"
  >
    <TagInput
      :model-value="names"
      :placeholder="$t('INBOX_MGMT.ADD.AGENTS.PICK_AGENTS')"
      :menu-items="items"
      show-dropdown
      skip-label-dedup
      :auto-open-dropdown="false"
      @add="add"
      @remove="remove"
    />
  </div>
</template>
