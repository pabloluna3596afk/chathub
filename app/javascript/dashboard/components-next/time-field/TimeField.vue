<script setup>
import { computed, nextTick, ref, useId, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import MenuPopover from 'next/dropdown-menu/MenuPopover.vue';
import Input from 'next/input/Input.vue';

const props = defineProps({
  id: { type: String, default: '' },
  trailingIcon: { type: Boolean, default: false },
  modelValue: { type: String, default: '' },
  label: { type: String, default: '' },
  ariaLabel: { type: String, default: '' },
  disabled: { type: Boolean, default: false },
  message: { type: String, default: '' },
  messageType: { type: String, default: 'info' },
});
const emit = defineEmits(['update:modelValue']);
const { t } = useI18n();
const generatedId = useId();
const inputId = computed(() => props.id || generatedId);
const MINUTES_PER_STEP = 15;
const MINUTES_PER_DAY = 24 * 60;
const open = ref(false);
const draft = ref(props.modelValue);
const invalid = ref(false);
const list = ref(null);
watch(
  () => props.modelValue,
  value => {
    draft.value = value;
    invalid.value = false;
  }
);
const times = Array.from(
  { length: MINUTES_PER_DAY / MINUTES_PER_STEP },
  (_, index) => {
    const minutes = index * MINUTES_PER_STEP;
    return `${String(Math.floor(minutes / 60)).padStart(2, '0')}:${String(minutes % 60).padStart(2, '0')}`;
  }
);
const selectedTime = computed(() => {
  const now = new Date();
  const [hours, minutes] = (
    props.modelValue || `${now.getHours()}:${now.getMinutes()}`
  )
    .split(':')
    .map(Number);
  return times[
    Math.min(
      times.length - 1,
      Math.round((hours * 60 + minutes) / MINUTES_PER_STEP)
    )
  ];
});
watch(open, async value => {
  if (!value) return;
  await nextTick();
  list.value
    ?.querySelector('[data-centered="true"]')
    ?.scrollIntoView?.({ block: 'center' });
});
const selectTime = value => {
  draft.value = value;
  invalid.value = false;
  emit('update:modelValue', value);
  open.value = false;
};
const validate = () => {
  if (!draft.value) {
    invalid.value = false;
    return;
  }
  if (!/^([01]\d|2[0-3]):[0-5]\d$/.test(draft.value)) {
    invalid.value = true;
    draft.value = props.modelValue;
    return;
  }
  invalid.value = false;
  emit('update:modelValue', draft.value);
};
</script>

<template>
  <div class="flex min-w-0 flex-col gap-1.5">
    <label
      v-if="label"
      :for="inputId"
      class="m-0 text-heading-3 text-n-slate-12"
    >
      {{ label }}
    </label>
    <MenuPopover
      v-model:open="open"
      align="start"
      panel-class="!min-w-0 w-28 max-w-[calc(100vw-2rem)]"
      :label="ariaLabel || label"
    >
      <template #trigger="{ toggle }">
        <div class="w-full relative">
          <Input
            :id="inputId"
            v-model="draft"
            :aria-label="ariaLabel || label || undefined"
            :disabled="disabled"
            placeholder="HH:mm"
            :aria-expanded="open"
            :aria-invalid="invalid"
            aria-haspopup="dialog"
            :message="invalid ? t('DATE_FIELD.INVALID_TIME') : message"
            :message-type="invalid ? 'error' : messageType"
            :custom-input-class="trailingIcon ? '!pe-9' : '!ps-9'"
            @click.stop="toggle"
            @blur="validate"
            @keydown.enter.prevent
            @enter="validate"
          >
            <template #prefix>
              <span
                class="pointer-events-none absolute top-4 z-10 -translate-y-1/2 i-lucide-clock size-3.5 text-n-slate-11"
                :class="trailingIcon ? 'end-3' : 'start-3'"
              />
            </template>
          </Input>
        </div>
      </template>
      <template #content>
        <div
          ref="list"
          v-overlay-scrollbar
          class="max-h-60 overflow-y-auto p-1 [scrollbar-width:thin] [&::-webkit-scrollbar-button]:hidden"
          role="listbox"
          :aria-label="ariaLabel || label"
        >
          <button
            v-for="value in times"
            :key="value"
            type="button"
            role="option"
            :aria-selected="value === modelValue"
            :data-centered="value === selectedTime"
            class="w-full rounded-md px-3 py-2 text-sm tabular-nums text-start"
            :class="
              value === modelValue
                ? 'bg-n-brand text-white'
                : 'text-n-slate-12 hover:bg-n-alpha-2'
            "
            @mousedown.prevent
            @click="selectTime(value)"
          >
            {{ value }}
          </button>
        </div>
      </template>
    </MenuPopover>
  </div>
</template>
