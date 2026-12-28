<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import Input from 'dashboard/components-next/input/Input.vue';
import ComboBox from 'dashboard/components-next/combobox/ComboBox.vue';
import TagMultiSelectComboBox from 'dashboard/components-next/combobox/TagMultiSelectComboBox.vue';
import Checkbox from 'dashboard/components-next/checkbox/Checkbox.vue';
import ResolveDateField from './ResolveDateField.vue';

const props = defineProps({
  attribute: { type: Object, required: true },
  modelValue: { type: [String, Number, Boolean, Array], default: null },
  error: { type: String, default: '' },
});
const emit = defineEmits(['update:modelValue', 'blur']);
const { t } = useI18n();
const id = computed(
  () =>
    `resolve-${props.attribute.attributeModel || 'conversation'}-${props.attribute.value}`
);
const options = computed(() =>
  (props.attribute.attributeValues || []).map(value => ({
    value,
    label: value,
  }))
);
const numeric = computed(() =>
  ['number', 'currency', 'percent'].includes(props.attribute.type)
);
const placeholder = computed(() => {
  const type = props.attribute.type;
  if (['multi_list', 'list'].includes(type))
    return t('BUSINESS_RULES.CLOSURE.SELECT_PLACEHOLDER');
  if (numeric.value) return t('BUSINESS_RULES.CLOSURE.VALUE_PLACEHOLDER');
  if (type === 'date') return t('BUSINESS_RULES.CLOSURE.DATE_PLACEHOLDER');
  if (type === 'datetime')
    return t(
      'CONVERSATION_WORKFLOW.REQUIRED_ATTRIBUTES.MODAL.PLACEHOLDERS.DATETIME'
    );
  if (type === 'link')
    return t(
      'CONVERSATION_WORKFLOW.REQUIRED_ATTRIBUTES.MODAL.PLACEHOLDERS.LINK'
    );
  return t('BUSINESS_RULES.CLOSURE.VALUE_PLACEHOLDER');
});
</script>

<template>
  <div
    data-resolve-field
    :data-field-key="attribute.key"
    class="flex min-w-0 flex-col gap-1.5"
  >
    <label
      :for="id"
      class="mb-0 text-[0.8125rem] leading-4 font-medium text-n-slate-12"
    >
      {{ attribute.label }}
    </label>
    <ComboBox
      v-if="attribute.type === 'list'"
      :id="id"
      :model-value="modelValue"
      :options="options"
      :aria-label="attribute.label"
      :aria-describedby="error ? `${id}-error` : undefined"
      :placeholder="placeholder"
      :show-search="false"
      chat-menu
      :has-error="Boolean(error)"
      teleport
      class="w-full"
      @update:model-value="emit('update:modelValue', $event)"
    />
    <TagMultiSelectComboBox
      v-else-if="attribute.type === 'multi_list'"
      :id="id"
      :aria-label="attribute.label"
      :aria-describedby="error ? `${id}-error` : undefined"
      compact
      :model-value="Array.isArray(modelValue) ? modelValue : []"
      :options="options"
      :placeholder="placeholder"
      :has-error="Boolean(error)"
      @update:model-value="emit('update:modelValue', $event)"
    />
    <ResolveDateField
      v-else-if="['date', 'datetime'].includes(attribute.type)"
      :id="id"
      :model-value="String(modelValue || '')"
      :label="attribute.label"
      :aria-describedby="error ? `${id}-error` : undefined"
      :datetime="attribute.type === 'datetime'"
      :placeholder="placeholder"
      :invalid="Boolean(error)"
      @update:model-value="emit('update:modelValue', $event)"
    />
    <div
      v-else-if="attribute.type === 'checkbox'"
      class="flex h-8 items-center"
    >
      <Checkbox
        :id="id"
        :model-value="modelValue === true"
        :aria-label="attribute.label"
        :aria-invalid="Boolean(error)"
        :aria-describedby="error ? `${id}-error` : undefined"
        @update:model-value="emit('update:modelValue', $event)"
      />
    </div>
    <Input
      v-else
      :id="id"
      :type="numeric ? 'number' : 'text'"
      :model-value="modelValue"
      :placeholder="placeholder"
      :aria-label="attribute.label"
      :aria-invalid="Boolean(error)"
      :aria-describedby="error ? `${id}-error` : undefined"
      :message-type="error ? 'error' : 'info'"
      @blur="emit('blur')"
      @update:model-value="emit('update:modelValue', $event)"
    />
    <p
      v-if="error"
      :id="`${id}-error`"
      role="alert"
      class="m-0 text-xs text-n-ruby-9"
    >
      {{ error }}
    </p>
  </div>
</template>
