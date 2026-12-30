<script setup>
import { ref, computed, watch, nextTick } from 'vue';
import { onClickOutside, useElementSize } from '@vueuse/core';
import {
  useFloatingPanel,
  FLOATING_PANEL_CLASS,
  FLOATING_PANEL_MAX_HEIGHT as MENU_MAX_HEIGHT,
} from 'dashboard/composables/useFloatingPanel';
import { useDropdownPosition } from 'dashboard/composables/useDropdownPosition';
import { useI18n } from 'vue-i18n';

import ComboBoxDropdown from 'dashboard/components-next/combobox/ComboBoxDropdown.vue';
import { includesText } from 'shared/helpers/textSearch';

const props = defineProps({
  compact: { type: Boolean, default: false },
  showSelection: { type: Boolean, default: true },
  id: { type: String, default: undefined },
  ariaLabel: { type: String, default: '' },
  ariaDescribedby: { type: String, default: undefined },
  options: {
    type: Array,
    required: true,
    validator: value =>
      value.every(option => 'value' in option && 'label' in option),
  },
  placeholder: {
    type: String,
    default: '',
  },
  modelValue: {
    type: Array,
    default: () => [],
  },
  disabled: {
    type: Boolean,
    default: false,
  },
  searchPlaceholder: {
    type: String,
    default: '',
  },
  emptyState: {
    type: String,
    default: '',
  },
  message: {
    type: String,
    default: '',
  },
  hasError: {
    type: Boolean,
    default: false,
  },
});

const emit = defineEmits(['update:modelValue']);

const { t } = useI18n();

const selectedValues = ref(props.modelValue);
const open = ref(false);
const search = ref('');
const dropdownRef = ref(null);
const comboboxRef = ref(null);
const triggerRef = ref(null);
const menuElement = computed(() => dropdownRef.value?.$el);
const { isFloating, teleportTarget } = useFloatingPanel(
  triggerRef,
  menuElement,
  open
);
const { width } = useElementSize(triggerRef);
const { fixedPosition, updatePosition } = useDropdownPosition(
  triggerRef,
  menuElement,
  open,
  { align: 'start', lockPlacement: true }
);
const panelStyle = computed(() => ({
  ...fixedPosition.value.style,
  width: `${width.value}px`,
  maxHeight: `${Math.min(MENU_MAX_HEIGHT, parseFloat(fixedPosition.value.style.maxHeight || MENU_MAX_HEIGHT))}px`,
}));
onClickOutside(
  comboboxRef,
  () => {
    open.value = false;
  },
  { ignore: [menuElement] }
);

const filteredOptions = computed(() => {
  return props.options.filter(option =>
    includesText(option.label, search.value)
  );
});

const selectPlaceholder = computed(() => {
  return props.placeholder || t('COMBOBOX.PLACEHOLDER');
});

const selectedTags = computed(() => {
  return selectedValues.value.map(value => {
    const option = props.options.find(opt => opt.value === value);
    return option || { value, label: value };
  });
});

const toggleOption = option => {
  const selected = selectedValues.value.includes(option.value);
  selectedValues.value = selected
    ? selectedValues.value.filter(value => value !== option.value)
    : [...selectedValues.value, option.value];
  emit('update:modelValue', selectedValues.value);
};

const removeTag = value => {
  selectedValues.value = selectedValues.value.filter(item => item !== value);
  emit('update:modelValue', selectedValues.value);
};

const toggleDropdown = () => {
  if (props.disabled) return;
  open.value = !open.value;
  if (open.value) {
    search.value = '';
    nextTick(() => {
      updatePosition();
      dropdownRef.value?.focus();
    });
  }
};

watch(
  () => props.modelValue,
  newValue => {
    selectedValues.value = newValue;
  }
);

defineExpose({
  toggleDropdown,
  open,
  disabled: props.disabled,
});
</script>

<template>
  <div
    ref="comboboxRef"
    class="relative w-full min-w-0"
    :class="{
      'cursor-not-allowed': disabled,
      'group/combobox': !disabled,
    }"
    @click.prevent
  >
    <div>
      <div
        :id="id"
        ref="triggerRef"
        role="button"
        :tabindex="disabled ? -1 : 0"
        :aria-label="ariaLabel || selectPlaceholder"
        :aria-describedby="ariaDescribedby"
        :aria-invalid="hasError || undefined"
        :aria-expanded="open"
        :aria-disabled="disabled || undefined"
        aria-haspopup="listbox"
        class="flex w-full gap-2 px-3 cursor-pointer"
        :class="{
          'h-8 min-h-8 items-center rounded-ctl border-0 outline outline-1 outline-offset-[-1px] bg-ctl-raised shadow-ctl-raised text-ctl motion-safe:transition-colors motion-safe:duration-200':
            compact,
          'flex-wrap py-2.5 border rounded-lg bg-n-alpha-black2 min-h-[42px] transition-all duration-500 ease-in-out':
            !compact,
          'border-n-ruby-8': !compact && hasError,
          'border-n-weak dark:border-n-weak hover:border-n-slate-6 dark:hover:border-n-slate-6':
            !compact && !hasError && !open,
          'border-n-brand': !compact && open,
          'outline-n-ruby-8': compact && hasError && !open,
          'outline-n-brand': compact && open,
          'outline-transparent focus-visible:outline-n-brand':
            compact && !open && !hasError,
          'cursor-not-allowed pointer-events-none opacity-50': disabled,
        }"
        @click="toggleDropdown"
        @keydown.down.prevent.stop="
          open ? dropdownRef?.focus() : toggleDropdown()
        "
        @keydown.up.prevent.stop="
          open ? dropdownRef?.focus() : toggleDropdown()
        "
        @keydown.enter.prevent.stop="toggleDropdown"
        @keydown.space.prevent.stop="toggleDropdown"
      >
        <div
          v-for="tag in compact ? [] : selectedTags"
          :key="tag.value"
          class="flex items-center justify-center max-w-full gap-1 px-2 py-0.5 rounded-lg bg-n-alpha-black1"
          @click.stop
        >
          <span class="flex-grow min-w-0 text-sm truncate text-n-slate-12">
            {{ tag.label }}
          </span>
          <span
            class="flex-shrink-0 cursor-pointer i-lucide-x size-3 text-n-slate-11"
            @click="removeTag(tag.value)"
          />
        </div>
        <span
          v-if="compact || selectedTags.length === 0"
          class="min-w-0 flex-1 truncate"
          :class="[
            compact ? 'text-ctl' : 'text-sm',
            selectedTags.length ? 'text-n-slate-12' : 'text-n-slate-11',
          ]"
        >
          {{
            showSelection && compact && selectedTags.length
              ? `${selectedTags[0].label}${selectedTags.length > 1 ? ` +${selectedTags.length - 1}` : ''}`
              : selectPlaceholder
          }}
        </span>
        <span
          v-if="compact"
          class="i-lucide-chevron-down ms-auto size-3.5 shrink-0 text-n-slate-11"
          aria-hidden="true"
        />
      </div>

      <Teleport :to="teleportTarget" :disabled="!isFloating">
        <ComboBoxDropdown
          ref="dropdownRef"
          :open="open"
          :options="filteredOptions"
          :search-value="search"
          :search-placeholder="searchPlaceholder"
          :empty-state="emptyState"
          :chat-menu="compact"
          :compact-rows="compact"
          multiple
          :selected-values="selectedValues"
          :portal="isFloating"
          :class="isFloating ? FLOATING_PANEL_CLASS : ''"
          :data-floating-panel="isFloating ? '' : undefined"
          :style="isFloating ? panelStyle : undefined"
          @update:search-value="search = $event"
          @select="toggleOption"
          @close="
            open = false;
            if ($event !== false) triggerRef.focus({ preventScroll: true });
          "
        />
      </Teleport>

      <p
        v-if="message"
        class="mt-2 mb-0 text-xs truncate transition-all duration-500 ease-in-out"
        :class="{
          'text-n-ruby-9': hasError,
          'text-n-slate-11': !hasError,
        }"
      >
        {{ message }}
      </p>
    </div>
  </div>
</template>
