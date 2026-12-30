<script setup>
import AssistantNameText from 'dashboard/components-next/AssistantNameText.vue';
import { ASSISTANT_NAME_MARKER } from 'dashboard/composables/useAssistantName';
import {
  ref,
  computed,
  watch,
  nextTick,
  inject,
  getCurrentInstance,
} from 'vue';
import {
  onClickOutside,
  useElementBounding,
  useElementSize,
} from '@vueuse/core';
import { useDropdownPosition } from 'dashboard/composables/useDropdownPosition';
import {
  useFloatingPanel,
  FLOATING_PANEL_CLASS,
  FLOATING_PANEL_MAX_HEIGHT as MENU_MAX_HEIGHT,
  FLOATING_PANEL_Z_INDEX,
} from 'dashboard/composables/useFloatingPanel';
import { useI18n } from 'vue-i18n';

import Button from 'dashboard/components-next/button/Button.vue';
import Avatar from 'next/avatar/Avatar.vue';
import TeamIcon from 'next/TeamIcon.vue';
import ComboBoxDropdown from 'dashboard/components-next/combobox/ComboBoxDropdown.vue';
import { includesText } from 'shared/helpers/textSearch';

const props = defineProps({
  hasThumbnail: { type: Boolean, default: false },
  chatMenu: { type: Boolean, default: false },
  compactRows: { type: Boolean, default: false },
  options: {
    type: Array,
    required: true,
    validator: value =>
      value.every(option => 'value' in option && 'label' in option),
  },
  id: { type: String, default: '' },
  label: { type: String, default: '' },
  help: { type: String, default: '' },
  loading: { type: Boolean, default: false },
  searchError: { type: Boolean, default: false },
  placeholder: { type: String, default: '' },
  ariaLabel: { type: String, default: '' },
  // Opt in to a caller's field style without changing other dashboard pickers.
  triggerClass: { type: String, default: '' },
  size: {
    type: String,
    default: 'md',
    validator: value => ['sm', 'md'].includes(value),
  },
  // Fallback label shown when the selected value is not in `options` yet
  // (e.g. API-backed lists that load lazily on open).
  displayLabel: { type: String, default: '' },
  modelValue: { type: [String, Number, Array], default: '' },
  multiple: { type: Boolean, default: false },
  resetOnSelect: { type: Boolean, default: false },
  allowDeselect: { type: Boolean, default: true },
  groups: { type: Array, default: () => [] },
  disabled: { type: Boolean, default: false },
  searchPlaceholder: { type: String, default: '' },
  emptyState: { type: String, default: '' },
  message: { type: String, default: '' },
  hasError: { type: Boolean, default: false },
  useApiResults: { type: Boolean, default: false },
  // Force floating outside clipping containers; dialogs and overflow parents are automatic.
  teleport: { type: Boolean, default: false },
  // undefined = auto (hide search when few options)
  showSearch: { type: Boolean, default: undefined },
  dropdownMaxHeight: { type: String, default: '' },
  // The list is as wide as its trigger; a small trigger (a compact button) can ask for a wider list, e.g. '17rem'.
  menuMinWidth: { type: String, default: '' },
  menuWidth: { type: String, default: '' },
  menuMaxWidth: { type: String, default: '' },
});
const emit = defineEmits(['update:modelValue', 'search', 'open', 'close']);
const selectedTeam = computed(
  () => props.options.find(option => option.value === props.modelValue)?.team
);
const { uid } = getCurrentInstance();
const uniqueId = computed(() => props.id || `combobox-${uid}`);
const SEARCH_OPTION_THRESHOLD = 6;
const MENU_GAP = 8;

const { t } = useI18n();

// A drawer can constrain all its pickers, including nested VariablePickers.
const dropdownBoundary = inject('comboboxBoundary', null);
const boundaryBounds = useElementBounding(dropdownBoundary);

const selectedValue = ref(props.modelValue);
const open = ref(false);
const search = ref('');
const dropdownRef = ref(null);
const comboboxRef = ref(null);
const triggerRef = ref(null);
const menuElement = computed(() => dropdownRef.value?.$el);
const { isFloating, teleportTarget } = useFloatingPanel(
  triggerRef,
  menuElement,
  open,
  computed(() => props.teleport)
);
const { width: triggerWidth } = useElementSize(triggerRef);
const { position, fixedPosition, updatePosition } = useDropdownPosition(
  triggerRef,
  menuElement,
  open,
  { align: 'start', lockPlacement: true }
);
const dropdownStyle = computed(() => {
  const style = {
    ...fixedPosition.value.style,
    position: 'fixed',
    width: props.menuWidth || `${triggerWidth.value}px`,
    minWidth: props.menuMinWidth || undefined,
    maxWidth: props.menuMaxWidth || undefined,
    zIndex: FLOATING_PANEL_Z_INDEX,
    maxHeight: `${Math.min(MENU_MAX_HEIGHT, parseFloat(fixedPosition.value.style.maxHeight || MENU_MAX_HEIGHT))}px`,
  };
  if (!dropdownBoundary?.value || !open.value) return style;

  const trigger = triggerRef.value.getBoundingClientRect();
  const spaceAbove = trigger.top - boundaryBounds.top.value - MENU_GAP;
  const spaceBelow = boundaryBounds.bottom.value - trigger.bottom - MENU_GAP;
  // Use a stable height cap so resizing the list cannot oscillate its placement.
  const placeAbove = spaceBelow < MENU_MAX_HEIGHT && spaceAbove > spaceBelow;
  delete style.top;
  delete style.bottom;
  style.top = placeAbove ? undefined : `${trigger.bottom + MENU_GAP}px`;
  style.bottom = placeAbove
    ? `calc(100vh - ${trigger.top - MENU_GAP}px)`
    : undefined;
  style.maxHeight = `${Math.max(0, Math.min(MENU_MAX_HEIGHT, placeAbove ? spaceAbove : spaceBelow))}px`;
  return style;
});

const showSearchField = computed(() => {
  if (typeof props.showSearch === 'boolean') return props.showSearch;
  return props.useApiResults || props.options.length > SEARCH_OPTION_THRESHOLD;
});

// Labels may carry the assistant-name marker (styled in the list); trigger and search use plain text.
const plain = text => String(text ?? '').replaceAll(ASSISTANT_NAME_MARKER, '');
const filteredOptions = computed(() => {
  if (props.useApiResults && search.value) {
    return props.options;
  }

  return props.options.filter(option =>
    [option.label, ...(option.searchTerms || [])].some(term =>
      includesText(plain(term), search.value)
    )
  );
});
const selectPlaceholder = computed(() => {
  return props.placeholder || t('COMBOBOX.PLACEHOLDER');
});
const selectedLabel = computed(() => {
  if (props.multiple) {
    const labels = props.options
      .filter(option => selectedValue.value.includes(option.value))
      .map(option => plain(option.label));
    return labels.length
      ? `${labels[0]}${labels.length > 1 ? ` +${labels.length - 1}` : ''}`
      : selectPlaceholder.value;
  }
  const selected = props.options.find(
    option => option.value === selectedValue.value
  );
  return (
    plain(selected?.label) || props.displayLabel || selectPlaceholder.value
  );
});

const hasSelection = computed(
  () => selectedLabel.value !== selectPlaceholder.value
);
const selectedThumbnail = computed(
  () =>
    props.hasThumbnail &&
    props.options.find(option =>
      props.multiple
        ? selectedValue.value.includes(option.value)
        : option.value === selectedValue.value
    )?.thumbnail
);

// A consumer can move the focus itself, such as back to the editor it inserts into.
const restoreTriggerFocus = async () => {
  await nextTick();
  const { activeElement } = document;
  if (
    activeElement !== document.body &&
    !menuElement.value?.contains(activeElement)
  )
    return;
  triggerRef.value
    ?.querySelector('button, input, [tabindex]')
    ?.focus({ preventScroll: true });
};

const selectOption = async option => {
  if (props.multiple) {
    selectedValue.value = selectedValue.value.includes(option.value)
      ? selectedValue.value.filter(value => value !== option.value)
      : [...selectedValue.value, option.value];
    emit('update:modelValue', selectedValue.value);
    return;
  }
  if (selectedValue.value === option.value && !props.allowDeselect) {
    open.value = false;
    search.value = '';
    await restoreTriggerFocus();
    return;
  }
  if (selectedValue.value === option.value) {
    selectedValue.value = '';
    emit('update:modelValue', '');
  } else {
    selectedValue.value = option.value;
    emit('update:modelValue', option.value);
  }
  if (props.resetOnSelect) selectedValue.value = '';
  open.value = false;
  search.value = '';
  await restoreTriggerFocus();
};

const toggleDropdown = async () => {
  if (props.disabled) return;
  open.value = !open.value;
  if (!open.value) return;
  search.value = '';
  emit('open');
  await nextTick();
  updatePosition();
  dropdownRef.value?.focus();
};

const captureEscape = event => {
  if (event.key !== 'Escape' || !open.value) return;
  event.preventDefault();
  event.stopPropagation();
  open.value = false;
  triggerRef.value?.querySelector('button')?.focus({ preventScroll: true });
  emit('close');
};

watch(
  () => props.modelValue,
  newValue => {
    selectedValue.value = newValue;
  }
);

onClickOutside(
  comboboxRef,
  () => {
    open.value = false;
  },
  { ignore: [dropdownRef] }
);
</script>

<template>
  <div
    ref="comboboxRef"
    class="relative w-full min-w-0"
    :class="{
      'cursor-not-allowed': disabled,
      'group/combobox': !disabled,
    }"
    @focusout="
      event => {
        if (
          event.relatedTarget &&
          !comboboxRef?.contains(event.relatedTarget) &&
          !dropdownRef?.$el?.contains(event.relatedTarget)
        )
          open = false;
      }
    "
    @click.prevent
    @keydown.capture="captureEscape"
  >
    <label
      v-if="label"
      :for="uniqueId"
      class="block mb-1.5 text-heading-3 text-n-slate-12"
    >
      {{ label }}
    </label>
    <!-- The menu anchors to the field itself, not to the help text under it. -->
    <div class="relative w-full min-w-0">
      <div ref="triggerRef" class="w-full">
        <slot name="trigger" :toggle="toggleDropdown" :open="open">
          <Button
            :id="uniqueId"
            :aria-invalid="hasError || undefined"
            :aria-describedby="
              [
                $attrs['aria-describedby'],
                help ? `${uniqueId}-help` : '',
                message ? `${uniqueId}-message` : '',
              ]
                .filter(Boolean)
                .join(' ') || undefined
            "
            variant="outline"
            :size="size"
            :color="hasError && !open ? 'ruby' : open ? 'blue' : 'slate'"
            :label="selectedLabel"
            trailing-icon
            :disabled="disabled"
            aria-haspopup="listbox"
            :aria-label="ariaLabel || undefined"
            :aria-expanded="open"
            no-animation
            class="justify-between w-full"
            :class="[
              triggerClass || 'focus:outline-n-brand',
              { focused: open, '!text-n-ink': hasSelection && !hasError },
            ]"
            :icon="open ? 'i-lucide-chevron-up' : 'i-lucide-chevron-down'"
            @keydown.down.prevent.stop="
              open ? dropdownRef?.focus() : toggleDropdown()
            "
            @keydown.up.prevent.stop="
              open ? dropdownRef?.focus() : toggleDropdown()
            "
            @click="toggleDropdown"
          >
            <template v-if="selectedThumbnail || selectedTeam" #default>
              <Avatar
                v-if="selectedThumbnail"
                :name="selectedThumbnail.name"
                :src="selectedThumbnail.src"
                :size="20"
                :rounded-full="selectedThumbnail.roundedFull ?? true"
              />
              <TeamIcon v-else :team="selectedTeam" />
              <span class="min-w-0 truncate">{{ selectedLabel }}</span>
            </template>
          </Button>
        </slot>
      </div>

      <Teleport :to="teleportTarget" :disabled="!isFloating">
        <ComboBoxDropdown
          ref="dropdownRef"
          v-model:search-value="search"
          :chat-menu="chatMenu"
          :compact-rows="compactRows"
          class="text-n-slate-12"
          :class="isFloating ? FLOATING_PANEL_CLASS : ''"
          :data-floating-panel="isFloating ? '' : undefined"
          :open="open"
          :loading="loading"
          :search-error="searchError"
          :options="filteredOptions"
          :has-thumbnail="hasThumbnail"
          :groups="groups"
          :multiple="multiple"
          :search-placeholder="searchPlaceholder"
          :empty-state="emptyState"
          :selected-values="selectedValue"
          :portal="isFloating"
          :show-search="showSearchField"
          :scroll-class="dropdownMaxHeight"
          :placement="position.class"
          :style="isFloating ? dropdownStyle : position.style"
          @retry="emit('search', search)"
          @search="emit('search', $event)"
          @select="selectOption"
          @close="
            open = false;
            if ($event !== false)
              triggerRef
                ?.querySelector('button')
                ?.focus({ preventScroll: true });
            emit('close');
          "
        >
          <template v-if="$slots.option" #option="slotProps">
            <slot name="option" v-bind="slotProps" />
          </template>
          <template v-if="$slots.footer" #footer="{ close }">
            <slot name="footer" :close="close" />
          </template>
        </ComboBoxDropdown>
      </Teleport>
    </div>

    <p
      v-if="help"
      :id="`${uniqueId}-help`"
      class="mt-2 mb-0 text-xs text-n-slate-11 whitespace-pre-line break-words"
    >
      <AssistantNameText :text="help" />
    </p>
    <p
      v-if="message"
      :id="`${uniqueId}-message`"
      :role="hasError ? 'alert' : undefined"
      class="mt-2 mb-0 text-xs whitespace-pre-line break-words transition-all duration-500 ease-in-out"
      :class="{
        'text-n-ruby-9': hasError,
        'text-n-slate-11': !hasError,
      }"
    >
      {{ message }}
    </p>
  </div>
</template>
