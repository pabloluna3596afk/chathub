<script setup>
import { ref } from 'vue';
import { useEventListener } from '@vueuse/core';
import Input from './Input.vue';
const props = defineProps({
  placeholder: { type: String, required: true },
  ariaLabel: { type: String, default: '' },
  size: {
    type: String,
    default: 'md',
    validator: value => ['sm', 'md'].includes(value),
  },
  // Beside 32 px buttons, such as the bar above a list.
  tall: { type: Boolean, default: false },
  clearable: { type: Boolean, default: true },
  clearOnEscape: { type: Boolean, default: true },
  disabled: { type: Boolean, default: false },
});

defineOptions({ inheritAttrs: false });

const modelValue = defineModel({ type: String, default: '' });
const container = ref(null);

const keyboardFocus = ref(false);
useEventListener(document, 'keydown', event => {
  if (event.key === 'Tab') keyboardFocus.value = true;
});
useEventListener(
  document,
  'pointerdown',
  () => {
    keyboardFocus.value = false;
  },
  { capture: true }
);

const focus = options => container.value.querySelector('input').focus(options);
const clearSearch = () => {
  if (props.disabled || !modelValue.value) return;
  const input = container.value.querySelector('input');
  input.value = '';
  input.dispatchEvent(new Event('input', { bubbles: true }));
  focus({ preventScroll: true });
};
const onEscape = event => {
  if (event.isComposing) return;
  if (!props.clearOnEscape) {
    event.preventDefault();
    return;
  }
  if (!props.clearable || !modelValue.value || event.isComposing) return;
  event.preventDefault();
  event.stopPropagation();
  clearSearch();
};

defineExpose({ focus });
</script>

<template>
  <div
    ref="container"
    :class="$attrs.class"
    :dir="$attrs.dir"
    class="relative w-full min-w-0 group"
  >
    <Input
      v-bind="{ ...$attrs, class: undefined }"
      v-model="modelValue"
      :placeholder="placeholder"
      :aria-label="ariaLabel || placeholder"
      :size="size"
      :disabled="disabled"
      type="search"
      class="[&>input]:ltr:!pl-8 [&>input]:rtl:!pr-8 [&>input]:!transition-none [&>input]:!outline-n-slate-7 [&>input::-webkit-search-cancel-button]:appearance-none"
      :class="{
        '[&>input]:!h-ctl': tall,
        '[&>input]:!h-7 [@media(hover:none)]:[&>input]:!h-8': !tall,
        '[&>input]:!pe-8': clearable,
        '[&>input:focus]:!outline-n-slate-8': !keyboardFocus,
        '[&>input:focus]:!outline-n-brand [&>input:focus]:!outline-2':
          keyboardFocus,
      }"
      @keydown.capture.esc="onEscape"
    >
      <template #prefix>
        <slot name="icon">
          <span
            aria-hidden="true"
            class="i-lucide-search absolute top-1/2 -translate-y-1/2 pointer-events-none text-n-slate-11 group-focus-within:text-n-slate-12 size-3.5 start-2.5"
          />
        </slot>
        <button
          v-if="clearable && modelValue"
          type="button"
          :disabled="disabled"
          :aria-label="$t('DATE_PICKER.CLEAR_BUTTON')"
          class="absolute end-0 top-1/2 -translate-y-1/2 flex items-center justify-center h-full w-7 !p-0 [@media(hover:none)]:after:absolute [@media(hover:none)]:after:size-10 text-n-slate-11 hover:bg-n-alpha-2 hover:text-n-slate-12 focus-visible:outline focus-visible:outline-2 focus-visible:outline-n-brand rounded-ctl disabled:opacity-50 disabled:cursor-not-allowed"
          @click="clearSearch"
        >
          <span aria-hidden="true" class="i-lucide-x shrink-0 size-3.5" />
        </button>
      </template>
    </Input>
  </div>
</template>
