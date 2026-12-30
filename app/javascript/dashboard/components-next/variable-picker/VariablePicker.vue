<script setup>
import { computed, defineAsyncComponent, ref, useAttrs, provide } from 'vue';
import { useI18n } from 'vue-i18n';
import { useMapGetter, useStore } from 'dashboard/composables/store';
import { useTemplateBindings } from 'dashboard/composables/useTemplateBindings';
import ComboBox from 'dashboard/components-next/combobox/ComboBox.vue';
import { sanitizeVariableSearchKey } from 'dashboard/helper/commons';
import CaretAnchoredPicker from 'dashboard/components-next/preview-picker/CaretAnchoredPicker.vue';
import Button from 'dashboard/components-next/button/Button.vue';

import {
  CHAT_ACTION_MENU_ROW_CLASS,
  CHAT_ACTION_MENU_NEUTRAL_CLASS,
} from 'dashboard/helper/chatActionMenu';
import { includesText } from 'shared/helpers/textSearch';
import { variableLabel } from 'dashboard/components-next/variable/variablePresentation';
import {
  variableExample,
  variableGroup,
} from 'dashboard/components-next/variable/variableExamples';

const props = defineProps({
  // A domain with its own rendering contract can supply the exact supported catalog.
  bindings: { type: Array, default: null },
  groupLabels: { type: Object, default: () => ({}) },
  presentation: {
    type: String,
    default: 'field',
    validator: value => ['field', 'insert', 'caret'].includes(value),
  },
  caretPosition: { type: Object, default: null },
  searchKey: { type: String, default: '' },
  size: { type: String, default: 'sm' },
  showLabel: { type: Boolean, default: true },
  mode: {
    type: String,
    default: 'read',
    validator: value => ['read', 'write'].includes(value),
  },
  modelValue: { type: String, default: '' },
  surface: { type: String, default: 'message' },
  writeContext: { type: String, default: 'whatsapp_flow' },
  valueFormat: {
    type: String,
    default: 'id',
    validator: value => ['id', 'alias', 'path'].includes(value),
  },
  scopes: {
    type: Array,
    default: () => [
      'system',
      'contact',
      'conversation',
      'appointment',
      'assistant',
      'company',
      'flow',
    ],
  },
  filter: { type: Function, default: () => true },
  allowNone: { type: Boolean, default: false },
  allowNoneLabel: { type: String, default: '' },
  disabled: { type: Boolean, default: false },
  hasError: { type: Boolean, default: false },
});
const emit = defineEmits([
  'update:modelValue',
  'select',
  'close',
  'removeTrigger',
]);

provide('compactActionMenu', true);

defineOptions({ inheritAttrs: false });
const { t, te } = useI18n();
const { bindings, status, refresh } = props.bindings
  ? {
      bindings: computed(() => props.bindings),
      status: ref('ready'),
      refresh: () => Promise.resolve(),
    }
  : useTemplateBindings(() => props.surface);
const currentRole = useMapGetter('getCurrentRole');
const isAdmin = computed(() => currentRole.value === 'administrator');
const store = useStore();
const AddAttribute = defineAsyncComponent(
  () =>
    import('dashboard/routes/dashboard/settings/attributes/AddAttribute.vue')
);
const showAddAttribute = ref(false);
const searchQuery = ref(sanitizeVariableSearchKey(props.searchKey));
const closeAddAttribute = async () => {
  showAddAttribute.value = false;
  await store.dispatch('attributes/get');
  await refresh();
};
const SCOPE_ORDER = [
  'system',
  'contact',
  'conversation',
  'appointment',
  'assistant',
  'company',
  'flow',
];
const catalog = bindings;
const eligible = computed(() =>
  catalog.value.filter(
    binding =>
      props.scopes.includes(binding.scope) &&
      (props.mode === 'read'
        ? binding.readable
        : binding.writable &&
          !binding.managedBy &&
          binding.writeContexts.includes(props.writeContext)) &&
      props.filter(binding)
  )
);
const labelFor = binding => {
  if (props.bindings || binding.reference.kind === 'custom_attribute')
    return binding.label;
  return variableLabel(binding, t, te);
};
const valueFor = binding => {
  if (props.valueFormat === 'alias') return binding.name;
  if (props.valueFormat === 'path') return binding.canonicalPath;
  return binding.id;
};
const bindingFor = value =>
  eligible.value.find(binding => valueFor(binding) === value);
const displayLabel = computed(() => {
  if (!props.modelValue) return '';
  const binding = bindingFor(props.modelValue);
  if (binding) return labelFor(binding);
  const key = `VARIABLES.LABELS.${props.modelValue}`;
  if (te(key)) return t(key);
  return t(
    status.value === 'ready'
      ? 'VARIABLE_PICKER.UNKNOWN'
      : 'VARIABLE_PICKER.LOADING'
  );
});
const select = value => {
  emit('update:modelValue', value);
  const binding = eligible.value.find(item => valueFor(item) === value);
  if (binding) emit('select', binding);
};
const unknown = computed(
  () =>
    status.value === 'ready' &&
    props.modelValue &&
    !eligible.value.some(binding => valueFor(binding) === props.modelValue)
);
const options = computed(() => [
  ...(props.allowNone
    ? [{ value: '', label: props.allowNoneLabel || t('VARIABLE_PICKER.NONE') }]
    : []),
  ...eligible.value
    .filter(
      (binding, index, all) =>
        props.valueFormat === 'alias' ||
        all.findIndex(item => item.id === binding.id) === index
    )
    .map(binding => ({
      value: valueFor(binding),
      label: labelFor(binding),
      group: variableGroup(binding),
      searchTerms: [binding.expression, binding.canonicalPath, binding.name],
    })),
]);
const caretItems = computed(() => {
  return options.value
    .map(option => {
      const binding = eligible.value.find(
        item => valueFor(item) === option.value
      );
      return {
        id: option.value,
        label: option.label,
        title: labelFor(binding),
        subtitle: variableExample(binding, t),
        searchTerms: option.searchTerms,
        group: t(
          `VARIABLE_PICKER.GROUPS.${variableGroup(binding).toUpperCase()}`
        ),
      };
    })
    .filter(item =>
      includesText(
        `${item.label} ${item.title} ${item.subtitle} ${item.searchTerms.join(' ')}`,
        searchQuery.value
      )
    );
});
const groups = computed(() =>
  SCOPE_ORDER.filter(scope =>
    eligible.value.some(binding => variableGroup(binding) === scope)
  ).map(scope => ({
    key: scope,
    label:
      props.groupLabels[scope] ||
      t(`VARIABLE_PICKER.GROUPS.${scope.toUpperCase()}`),
    emptyState: t(
      catalog.value.some(binding => binding.scope === scope)
        ? 'VARIABLE_PICKER.NO_COMPATIBLE'
        : 'VARIABLE_PICKER.NO_ATTRIBUTES'
    ),
  }))
);
const attrs = useAttrs();
const comboAttrs = computed(() => {
  const { class: className, ...rest } = attrs;
  return rest;
});
const placeholder = computed(() =>
  props.presentation === 'insert'
    ? t('VARIABLES.INSERT')
    : attrs.placeholder || t('VARIABLE_PICKER.PLACEHOLDER')
);
</script>

<template>
  <div class="w-full min-w-0 text-n-slate-12" :class="$attrs.class">
    <CaretAnchoredPicker
      v-if="presentation === 'caret'"
      v-model:search="searchQuery"
      fit-content
      :caret-position="caretPosition"
      :list-max-width="24 * 16"
      :items="status === 'ready' ? caretItems : []"
      :is-loading="status === 'loading'"
      :search-placeholder="$t('VARIABLE_PICKER.SEARCH')"
      :empty-label="$t('VARIABLE_PICKER.EMPTY')"
      @select="select($event.id)"
      @close="emit('close')"
      @remove-trigger="emit('removeTrigger')"
    >
      <template #item="{ item }">
        <span class="min-w-0 flex-1 truncate text-ctl">{{ item.title }}</span>
        <span class="min-w-0 max-w-[55%] truncate text-xs text-n-slate-11">{{
          item.subtitle
        }}</span>
      </template>
      <template #filters>
        <div
          v-if="status === 'error'"
          role="alert"
          class="p-3 text-sm text-n-ruby-11"
        >
          {{ $t('VARIABLE_PICKER.ERROR') }}
          <Button
            type="button"
            sm
            ghost
            :label="$t('VARIABLE_PICKER.RETRY')"
            @click="refresh"
          />
        </div>
      </template>
    </CaretAnchoredPicker>
    <p
      v-if="presentation !== 'caret' && status === 'loading'"
      role="status"
      class="mb-2 text-sm text-n-slate-11"
    >
      {{ $t('VARIABLE_PICKER.LOADING') }}
    </p>
    <div
      v-if="presentation !== 'caret' && status === 'error'"
      role="alert"
      class="mb-2 text-sm text-n-ruby-11"
    >
      {{ $t('VARIABLE_PICKER.ERROR') }}
      <Button
        type="button"
        sm
        ghost
        :label="$t('VARIABLE_PICKER.RETRY')"
        @click="refresh"
      />
    </div>
    <ComboBox
      v-if="presentation !== 'caret'"
      v-bind="comboAttrs"
      :model-value="modelValue"
      :reset-on-select="presentation === 'insert'"
      :options="options"
      :groups="groups"
      :disabled="disabled || status === 'loading' || status === 'error'"
      :display-label="displayLabel"
      :message="unknown ? $t('VARIABLE_PICKER.UNKNOWN') : ''"
      :has-error="hasError || Boolean(unknown)"
      :placeholder="placeholder"
      :search-placeholder="$t('VARIABLE_PICKER.SEARCH')"
      :empty-state="$t('VARIABLE_PICKER.EMPTY')"
      teleport
      :menu-width="presentation === 'insert' ? 'max-content' : undefined"
      :menu-min-width="presentation === 'insert' ? '0' : '17rem'"
      :menu-max-width="
        presentation === 'insert' ? 'min(24rem, calc(100vw - 2rem))' : undefined
      "
      dropdown-max-height="max-h-80"
      show-search
      @close="emit('close')"
      @update:model-value="select($event)"
    >
      <template #option="{ option }">
        <span class="flex w-full min-w-0 items-center gap-2">
          <span class="min-w-0 flex-1 truncate">{{
            bindingFor(option.value)
              ? labelFor(bindingFor(option.value))
              : option.label
          }}</span>
          <span
            v-if="bindingFor(option.value)"
            class="min-w-0 max-w-[55%] truncate text-xs text-n-slate-11"
            >{{ variableExample(bindingFor(option.value), t) }}</span
          >
        </span>
      </template>
      <template v-if="presentation === 'insert'" #trigger="{ toggle, open }">
        <Button
          v-tooltip="showLabel ? null : placeholder"
          type="button"
          :size="size"
          ghost
          slate
          intent="tertiary"
          icon="i-lucide-plus"
          :label="showLabel ? placeholder : ''"
          :aria-label="placeholder"
          aria-haspopup="listbox"
          :aria-expanded="open"
          :disabled="disabled || status === 'loading' || status === 'error'"
          @click="toggle"
        />
      </template>
      <template v-if="isAdmin && !props.bindings" #footer="{ close }">
        <Button
          type="button"
          ghost
          slate
          sm
          class="w-full !justify-start !h-auto !text-[0.8125rem] !leading-4 !font-normal !px-2.5 !py-[0.3125rem]"
          :class="[CHAT_ACTION_MENU_ROW_CLASS, CHAT_ACTION_MENU_NEUTRAL_CLASS]"
          icon="i-lucide-plus"
          :label="$t('VARIABLE_PICKER.CREATE_ATTRIBUTE')"
          data-testid="variable-create-attribute"
          @click="
            close();
            showAddAttribute = true;
          "
        />
      </template>
    </ComboBox>
    <AddAttribute
      v-if="showAddAttribute"
      :selected-attribute-model-tab="1"
      :on-close="closeAddAttribute"
    />
  </div>
</template>
