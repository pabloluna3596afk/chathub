<script setup>
/**
 * Outlined floating-label select using DropdownMenu (same pattern as list custom attributes).
 */
import { computed, ref, useId } from 'vue';
import { isAIAssigneeType } from 'dashboard/helper/assigneeHelper';
import { CRM_RAISED_SURFACE } from 'dashboard/helper/crmSurface';
import OutlinedAttributeField from 'dashboard/components-next/CustomAttributes/OutlinedAttributeField.vue';
import MenuPopover from 'dashboard/components-next/dropdown-menu/MenuPopover.vue';
import Avatar from 'next/avatar/Avatar.vue';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import TeamIcon from 'next/TeamIcon.vue';

const props = defineProps({
  compact: { type: Boolean, default: false },
  /** Plain row: label on the start side, value and chevron on the end side. */
  row: { type: Boolean, default: false },
  label: { type: String, required: true },
  options: { type: Array, default: () => [] },
  selectedItem: { type: Object, default: null },
  placeholder: { type: String, default: '' },
  showSearch: { type: Boolean, default: true },
  disabled: { type: Boolean, default: false },
  /** Show avatar thumbnails in the menu (agents). */
  hasThumbnail: { type: Boolean, default: false },
  teamOptions: { type: Boolean, default: false },
});

const emit = defineEmits(['select']);

const showMenu = ref(false);
const fieldId = useId();

const hasValue = computed(() => {
  const item = props.selectedItem;
  if (!item) return false;
  // id 0 / null used as "None"
  return item.id !== null && item.id !== undefined && item.id !== 0;
});

const displayLabel = computed(() => {
  if (hasValue.value) return props.selectedItem.name || '';
  return props.selectedItem?.name || props.placeholder || '';
});

const sameId = (a, b) => {
  if (a === b) return true;
  if (a == null || b == null) return a === b;
  return String(a) === String(b);
};

// A person and an assistant can share the same numeric id, so when both carry an assignee type
// (people, bots, Captain) the type has to match too or two rows would show as selected.
const isSelectedOption = option => {
  const selected = props.selectedItem;
  if (!selected || !sameId(option.id, selected.id)) return false;
  if (!option.assignee_type || !selected.assignee_type) return true;
  return option.assignee_type === selected.assignee_type;
};

const menuItems = computed(() =>
  (props.options || []).map(option => ({
    label: option.name,
    value: option.id,
    action: 'select',
    team: props.teamOptions && option.id ? option : undefined,
    isSelected: isSelectedOption(option),
    // The image already identifies the assignee; the icon is only the fallback when there is none.
    icon:
      props.teamOptions || option.thumbnail
        ? undefined
        : option.icon || undefined,
    thumbnail:
      props.hasThumbnail && option.id && option.name
        ? {
            name: option.name,
            src: option.thumbnail || '',
            roundedFull: !isAIAssigneeType(option.assignee_type),
          }
        : undefined,
    option,
  }))
);

const onTriggerClick = () => {
  if (!props.disabled) showMenu.value = !showMenu.value;
};

const onAction = item => {
  const selected =
    item.option || props.options.find(o => sameId(o.id, item.value)) || null;
  emit('select', selected);
};
</script>

<template>
  <component
    :is="compact || row ? 'div' : OutlinedAttributeField"
    v-bind="
      compact || row ? {} : { label, filled: true, focused: showMenu, disabled }
    "
    :class="[
      compact ? 'flex min-w-0 flex-col gap-1.5' : '',
      row
        ? 'grid min-w-0 grid-cols-[6rem_minmax(0,1fr)] items-center gap-2'
        : '',
    ]"
  >
    <span v-if="row" class="text-xs text-n-slate-10">{{ label }}</span>
    <label
      v-if="compact"
      :for="fieldId"
      class="text-heading-3 text-n-slate-12"
      >{{ label }}</label
    >
    <MenuPopover
      v-model:open="showMenu"
      :chat-menu="compact"
      :menu-items="menuItems"
      :show-search="showSearch"
      :label="label"
      match-width
      align="start"
      panel-class="min-w-[14rem] max-w-[calc(100vw-2rem)]"
      @action="onAction"
    >
      <template #trigger>
        <button
          :id="fieldId"
          type="button"
          :disabled="disabled"
          :aria-label="label"
          aria-haspopup="menu"
          :aria-expanded="showMenu"
          class="relative flex items-center justify-start w-full min-h-8 gap-1.5 text-start"
          :class="[
            compact
              ? [
                  CRM_RAISED_SURFACE,
                  'h-8 rounded-ctl px-3 text-ctl outline-none focus-visible:outline focus-visible:outline-2 focus-visible:outline-n-brand',
                ]
              : '',
            row
              ? 'min-h-5 rounded-md !px-0 outline-none focus-visible:outline focus-visible:outline-2 focus-visible:outline-n-brand'
              : '',
            { 'cursor-pointer': !disabled, 'z-50': showMenu },
          ]"
          @click="onTriggerClick"
        >
          <Avatar
            v-if="hasThumbnail && hasValue"
            :name="selectedItem.name"
            :src="selectedItem.thumbnail"
            :status="selectedItem.availability_status"
            :size="20"
            hide-offline-status
            :rounded-full="!isAIAssigneeType(selectedItem.assignee_type)"
            class="shrink-0"
          />
          <Icon
            v-else-if="!teamOptions && hasValue && selectedItem.icon"
            :icon="selectedItem.icon"
            class="size-4 shrink-0 text-n-slate-11"
          />
          <TeamIcon v-else-if="teamOptions && hasValue" :team="selectedItem" />
          <span
            class="flex-1 min-w-0 text-sm text-start truncate"
            :class="hasValue ? 'text-n-slate-12' : 'text-n-slate-11'"
          >
            {{ displayLabel || '\u00A0' }}
          </span>
          <span
            class="i-lucide-chevron-down size-3.5 shrink-0 text-n-slate-11"
            :class="{ 'rotate-180': showMenu }"
          />
        </button>
      </template>
    </MenuPopover>
  </component>
</template>
