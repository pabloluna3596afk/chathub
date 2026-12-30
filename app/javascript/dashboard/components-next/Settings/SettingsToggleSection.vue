<script setup>
import AssistantNameText from 'dashboard/components-next/AssistantNameText.vue';
import ToggleSwitch from 'dashboard/components-next/switch/Switch.vue';
import { ASSISTANT_NAME_MARKER } from 'dashboard/composables/useAssistantName';

defineProps({
  header: {
    type: String,
    required: true,
  },
  description: {
    type: String,
    default: '',
  },
  compact: {
    type: Boolean,
    default: false,
  },
  hideToggle: {
    type: Boolean,
    default: false,
  },
});

const modelValue = defineModel({ type: Boolean, default: false });
</script>

<template>
  <div
    class="flex flex-col items-start outline outline-1 -outline-offset-1 outline-n-weak rounded-xl [interpolate-size:allow-keywords]"
  >
    <slot name="headerRow">
      <div class="flex flex-col gap-1 items-start w-full py-3">
        <div class="flex items-center gap-3 w-full justify-between px-4">
          <span class="text-heading-3 text-n-slate-12">
            <slot name="header"><AssistantNameText :text="header" /></slot>
          </span>
          <template v-if="hideToggle">
            <slot name="hiddenToggle">
              <div class="size-2" />
            </slot>
          </template>
          <ToggleSwitch
            v-else
            v-model="modelValue"
            :aria-label="header.replaceAll(ASSISTANT_NAME_MARKER, '')"
          />
        </div>
        <span v-if="description" class="text-body-main text-n-slate-11 px-4">
          <AssistantNameText :text="description" />
        </span>
        <slot />
      </div>
    </slot>
    <div
      v-if="$slots.editor"
      class="w-full border-t border-n-weak"
      :class="{ 'p-0': compact, 'px-4 pb-4 pt-2': !compact }"
    >
      <slot name="editor" />
    </div>
  </div>
</template>
