<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import { resourceFields, resourceName } from './presetFields';

const props = defineProps({
  resource: { type: Object, required: true },
  showName: { type: Boolean, default: true },
});
const { t } = useI18n();
const name = computed(() => resourceName(props.resource));
const fields = computed(() => resourceFields(props.resource, t));
</script>

<template>
  <div class="grid gap-1 break-words text-xs leading-4 text-n-ink-2">
    <span v-if="showName" class="font-medium text-n-ink">
      {{ t(`SETTINGS_PRESETS.AREAS.${resource.kind}`) }}: {{ name }}
    </span>
    <span v-if="resource.exists">{{ t('SETTINGS_PRESETS.REUSE') }}</span>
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
