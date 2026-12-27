<script setup>
import ResolveAttributeField from './ResolveAttributeField.vue';

defineProps({
  groups: { type: Array, required: true },
  values: { type: Object, required: true },
  errors: { type: Object, required: true },
});
const emit = defineEmits(['update', 'blur']);
</script>

<template>
  <div class="flex flex-col gap-3">
    <div
      v-for="group in groups"
      :key="group.root.key"
      class="flex flex-col gap-3"
    >
      <ResolveAttributeField
        :attribute="group.root"
        :model-value="values[group.root.key]"
        :error="errors[group.root.key]"
        @update:model-value="emit('update', group.root, $event)"
        @blur="emit('blur', group.root)"
      />
      <TransitionGroup
        v-if="group.children.length"
        appear
        tag="div"
        class="flex flex-col gap-3 border-s-2 border-n-slate-5 ps-3"
        enter-active-class="motion-safe:transition-opacity motion-safe:duration-150 motion-reduce:transition-none"
        enter-from-class="motion-safe:opacity-0"
        enter-to-class="opacity-100"
      >
        <ResolveAttributeField
          v-for="field in group.children"
          :key="field.key"
          :attribute="field"
          :model-value="values[field.key]"
          :error="errors[field.key]"
          @update:model-value="emit('update', field, $event)"
          @blur="emit('blur', field)"
        />
      </TransitionGroup>
    </div>
  </div>
</template>
