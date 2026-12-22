<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';

const props = defineProps({ resource: { type: Object, required: true } });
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
</script>

<template>
  <div
    class="border-s border-crm-menu-group-line py-1 ps-3 text-xs leading-4 text-crm-menu-strong dark:border-crm-menu-group-line-dark dark:text-crm-menu-strong-dark break-words"
  >
    <p class="mb-1 font-medium">
      {{ t(`SETTINGS_PRESETS.AREAS.${resource.kind}`) }}: {{ name }}
    </p>
    <p class="mb-2 text-crm-menu-text dark:text-crm-menu-text-dark">
      {{
        resource.exists
          ? t('SETTINGS_PRESETS.REUSE')
          : t('SETTINGS_PRESETS.CREATE')
      }}
    </p>
    <template v-if="!resource.exists">
      <p v-if="attributes.attribute_key" class="mb-1">
        {{ t('SETTINGS_PRESETS.KEY') }}: {{ attributes.attribute_key }}
      </p>
      <p v-if="attributes.attribute_display_type" class="mb-1">
        {{ t('SETTINGS_PRESETS.TYPE') }}:
        {{ t(`SETTINGS_PRESETS.TYPES.${attributes.attribute_display_type}`) }}
      </p>
      <p v-if="attributes.attribute_model" class="mb-1">
        {{ t('SETTINGS_PRESETS.MODEL') }}:
        {{ t(`SETTINGS_PRESETS.MODELS.${attributes.attribute_model}`) }}
      </p>
      <p v-if="attributes.attribute_values" class="mb-1">
        {{ t('SETTINGS_PRESETS.VALUES') }}:
        {{ attributes.attribute_values.join(', ') }}
      </p>
      <p v-if="attributes.content" class="m-0 whitespace-pre-wrap">
        {{ attributes.content }}
      </p>
      <p v-if="note" class="m-0 whitespace-pre-wrap">
        {{ t('SETTINGS_PRESETS.NOTE') }}: {{ note }}
      </p>
    </template>
  </div>
</template>
