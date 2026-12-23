<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';

const props = defineProps({
  resource: { type: Object, required: true },
  showName: { type: Boolean, default: true },
});
const { t } = useI18n();
const attributes = computed(() => props.resource.attributes);
const name = computed(
  () =>
    props.resource.existing_name ||
    attributes.value.attribute_display_name ||
    attributes.value.name ||
    attributes.value.title ||
    attributes.value.short_code
);
const note = computed(
  () =>
    attributes.value.actions?.find(
      action => action.action_name === 'add_private_note'
    )?.action_params[0]
);

const fields = computed(() => {
  if (props.resource.exists) return [];
  const {
    attribute_key: key,
    attribute_display_type: type,
    attribute_model: model,
    attribute_values: values,
    content,
  } = attributes.value;

  return [
    { label: t('SETTINGS_PRESETS.KEY'), value: key },
    {
      label: t('SETTINGS_PRESETS.TYPE'),
      value: type && t(`SETTINGS_PRESETS.TYPES.${type}`),
    },
    {
      label: t('SETTINGS_PRESETS.MODEL'),
      value: model && t(`SETTINGS_PRESETS.MODELS.${model}`),
    },
    { label: t('SETTINGS_PRESETS.VALUES'), value: values?.join(', ') },
    { label: '', value: content },
    { label: t('SETTINGS_PRESETS.NOTE'), value: note.value },
  ].filter(field => field.value);
});
</script>

<template>
  <div class="grid gap-1 break-words text-xs leading-4 text-n-ink-2">
    <p v-if="showName" class="m-0 font-medium text-n-ink">
      {{ t(`SETTINGS_PRESETS.AREAS.${resource.kind}`) }}: {{ name }}
    </p>
    <p class="m-0">
      {{
        resource.exists
          ? t('SETTINGS_PRESETS.REUSE')
          : t('SETTINGS_PRESETS.CREATE')
      }}
    </p>
    <dl
      v-if="fields.length"
      class="m-0 grid grid-cols-[auto_1fr] gap-x-3 gap-y-1"
    >
      <template v-for="field in fields" :key="field.label">
        <dt v-if="field.label" class="font-normal">{{ field.label }}</dt>
        <dd
          class="m-0 min-w-0 whitespace-pre-wrap text-n-ink"
          :class="{ 'col-span-2': !field.label }"
        >
          {{ field.value }}
        </dd>
      </template>
    </dl>
  </div>
</template>
