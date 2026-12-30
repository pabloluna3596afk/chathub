<script setup>
import { computed, nextTick, ref } from 'vue';
import { useI18n } from 'vue-i18n';

import Button from 'dashboard/components-next/button/Button.vue';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import TeamIcon from 'dashboard/components-next/TeamIcon.vue';
import MenuItem from 'dashboard/components-next/dropdown-menu/MenuItem.vue';
import ListFilterMenu from 'dashboard/components-next/list-toolbar/ListFilterMenu.vue';
import { CHAT_ACTION_TOOLTIP_CLASS } from 'dashboard/helper/chatActionTooltip';
import {
  emptyValue,
  hasValue,
  menuSections,
  nextValue,
  selectedLabels,
  singleSelectedOption,
} from 'dashboard/components-next/list-toolbar/filterState';

const props = defineProps({
  modelValue: { type: [String, Number, Array], default: 'all' },
  label: { type: String, required: true },
  options: { type: Array, default: () => [] },
  icon: { type: String, default: '' },
  actionKey: { type: String, default: 'filter' },
  // Value that means "not filtering". A multiple filter uses an empty list.
  defaultValue: { type: [String, Number], default: 'all' },
  multiple: { type: Boolean, default: false },
  showValue: { type: Boolean, default: true },
  truncateValue: { type: Boolean, default: true },
});

const emit = defineEmits(['update:modelValue']);

const { t } = useI18n();
const isOpen = ref(false);
const root = ref(null);
const menu = ref(null);
const valueText = ref(null);
const isCut = ref(false);

const filter = computed(() => ({
  key: props.actionKey,
  options: props.options,
  value: props.modelValue,
  defaultValue: props.defaultValue,
  multiple: props.multiple,
}));
const labels = computed(() => selectedLabels(filter.value));
const selectedTeam = computed(() => singleSelectedOption(filter.value)?.team);
const isSet = computed(
  () => props.showValue && hasValue(filter.value) && labels.value.length > 0
);
const allValues = computed(() => labels.value.join(', '));
const shortValue = computed(() =>
  labels.value.length > 1
    ? t('LIST_TOOLBAR.MORE_VALUES', {
        first: labels.value[0],
        n: labels.value.length - 1,
      })
    : labels.value[0]
);
const fullLabel = computed(() =>
  t('LIST_TOOLBAR.FILTER_VALUE', { name: props.label, value: allValues.value })
);

// A single, fully visible value needs no tooltip.
const tooltip = computed(() => ({
  content: allValues.value,
  placement: 'bottom',
  always: labels.value.length > 1,
  popperClass: CHAT_ACTION_TOOLTIP_CLASS,
  disabled: isOpen.value || (labels.value.length < 2 && !isCut.value),
}));
const measure = () => {
  const element = valueText.value;
  isCut.value = Boolean(element) && element.scrollWidth > element.clientWidth;
};

const update = value => emit('update:modelValue', value);
const onAction = ({ value }) => update(nextValue(filter.value, value));

const clearSelection = () => {
  update(emptyValue(filter.value));
  menu.value?.focusFirst();
};
const removeFilter = async () => {
  isOpen.value = false;
  update(emptyValue(filter.value));
  await nextTick();
  root.value?.querySelector('button')?.focus({ preventScroll: true });
};
</script>

<template>
  <div ref="root" class="min-w-0 shrink-0">
    <ListFilterMenu
      ref="menu"
      v-model:open="isOpen"
      :menu-sections="menuSections(filter)"
      :show-search="options.length > 6"
      :label="label"
      :close-on-select="!multiple"
      panel-class="min-w-52 max-w-80"
      @action="onAction"
    >
      <template #trigger="{ toggle }">
        <div
          v-if="isSet"
          class="inline-flex h-ctl min-w-0 items-center rounded-ctl bg-n-blue-3 text-ctl outline outline-1 -outline-offset-1 outline-n-blue-7"
        >
          <button
            v-tooltip="tooltip"
            type="button"
            class="inline-flex h-full min-w-0 items-center gap-1.5 rounded-s-ctl border-0 pe-1 ps-2.5 text-ctl hover:bg-n-blue-4 focus-visible:outline focus-visible:outline-2 focus-visible:outline-n-brand"
            aria-haspopup="dialog"
            :aria-expanded="isOpen"
            :aria-label="fullLabel"
            :data-testid="`filter-${actionKey}`"
            @pointerenter="measure"
            @focus="measure"
            @keydown.delete.prevent="removeFilter"
            @click="toggle"
          >
            <TeamIcon v-if="selectedTeam" :team="selectedTeam" />
            <Icon
              v-else-if="icon"
              :icon="icon"
              class="size-3.5 shrink-0 text-n-slate-12"
            />
            <span class="shrink-0 whitespace-nowrap text-n-slate-11">
              {{ $t('LIST_TOOLBAR.FILTER_NAME', { name: label }) }}
            </span>
            <span
              ref="valueText"
              class="min-w-0 font-medium text-n-blue-11"
              :class="
                truncateValue ? 'max-w-[8.75rem] truncate' : 'whitespace-nowrap'
              "
            >
              {{ shortValue }}
            </span>
          </button>
          <button
            type="button"
            class="relative flex h-full w-7 shrink-0 items-center justify-center rounded-e-ctl border-0 p-0 text-n-blue-11 hover:bg-n-blue-4 focus-visible:outline focus-visible:outline-2 focus-visible:outline-n-brand [@media(hover:none)]:before:absolute [@media(hover:none)]:before:inset-x-0 [@media(hover:none)]:before:-inset-y-1 [@media(hover:none)]:before:content-['']"
            :aria-label="
              $t('LIST_TOOLBAR.REMOVE_FILTER', {
                name: label,
                value: allValues,
              })
            "
            :data-testid="`filter-${actionKey}-remove`"
            @click="removeFilter"
          >
            <span aria-hidden="true" class="i-lucide-x size-3.5" />
          </button>
        </div>
        <Button
          v-else
          :icon="icon || undefined"
          color="slate"
          size="sm"
          class="!gap-1.5"
          aria-haspopup="dialog"
          :aria-expanded="isOpen"
          :data-testid="`filter-${actionKey}`"
          @click="toggle"
        >
          <span class="min-w-0 truncate">{{ label }}</span>
          <Icon icon="i-lucide-chevron-down" class="size-3 shrink-0" />
        </Button>
      </template>
      <template v-if="multiple && isSet" #footer>
        <MenuItem chat-menu role="menuitem" @click="clearSelection">
          {{ $t('LIST_TOOLBAR.CLEAR_SELECTION') }}
        </MenuItem>
      </template>
    </ListFilterMenu>
  </div>
</template>
