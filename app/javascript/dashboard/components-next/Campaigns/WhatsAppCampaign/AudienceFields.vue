<script setup>
import { computed, ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { useTemplateBindings } from 'dashboard/composables/useTemplateBindings';
import ContactAPI from 'dashboard/api/contacts';
import Button from 'dashboard/components-next/button/Button.vue';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import TagMultiSelectComboBox from 'dashboard/components-next/combobox/TagMultiSelectComboBox.vue';
import AudienceLabelContacts from './AudienceLabelContacts.vue';

const props = defineProps({
  audiencePreview: { type: Object, default: null },
  processedParams: { type: Object, default: () => ({}) },
  isLoading: { type: Boolean, default: false },
  hasError: { type: Boolean, default: false },
  labels: { type: Array, default: () => [] },
});
const emit = defineEmits(['retry']);
const audienceIds = defineModel({ type: Array, default: () => [] });
const { t, te } = useI18n();
const { bindings } = useTemplateBindings('campaign');
const contactCounts = ref({});
const countErrors = ref({});
const labelOptions = computed(() =>
  props.labels.map(label => ({ value: label.id, label: label.title }))
);
const selectedLabels = computed(() =>
  props.labels.filter(label => audienceIds.value.includes(label.id))
);
const progressText = computed(() => {
  if (props.audiencePreview?.total === undefined)
    return t('CAMPAIGN.WHATSAPP.FORM.AUDIENCE.COUNTING_START');
  const values = {
    count: props.audiencePreview.delivery?.processed ?? 0,
    total: props.audiencePreview.total,
  };
  return props.hasError
    ? t('CAMPAIGN.WHATSAPP.FORM.AUDIENCE.COUNT_PAUSED', values)
    : t('CAMPAIGN.WHATSAPP.FORM.AUDIENCE.COUNTING', values);
});
const fetchContactCount = async label => {
  countErrors.value[label.id] = false;
  try {
    const { data } = await ContactAPI.get(1, 'name', label.title);
    contactCounts.value[label.id] = data.meta.count;
  } catch {
    countErrors.value[label.id] = true;
  }
};
watch(
  selectedLabels,
  labels =>
    labels
      .filter(label => contactCounts.value[label.id] === undefined)
      .forEach(fetchContactCount),
  { immediate: true }
);
const removeLabel = id => {
  audienceIds.value = audienceIds.value.filter(value => value !== id);
};
const fieldName = field => {
  const [section, key] = field.split('.');
  const expression = props.processedParams[section]?.[key];
  const binding = bindings.value.find(
    item => item.expression === expression?.trim()
  );
  const labelKey = `VARIABLES.LABELS.${binding?.reference.path}`;
  if (binding) return te(labelKey) ? t(labelKey) : binding.label;
  return key && !/^\d+$/.test(key)
    ? key.replace(/_/g, ' ')
    : t('CAMPAIGN.WHATSAPP.FORM.AUDIENCE.TEMPLATE_DATA');
};
</script>

<template>
  <div class="flex flex-col gap-1.5">
    <label for="campaign-audience" class="text-heading-3 text-n-slate-12">{{
      t('CAMPAIGN.WHATSAPP.FORM.AUDIENCE.LABELS.LABEL')
    }}</label>
    <TagMultiSelectComboBox
      id="campaign-audience"
      v-model="audienceIds"
      compact
      :show-selection="false"
      :options="labelOptions"
      :placeholder="t('CAMPAIGN.WHATSAPP.FORM.AUDIENCE.ADD_LABELS')"
    />
  </div>
  <div v-if="selectedLabels.length" class="flex flex-col gap-3">
    <div
      v-for="label in selectedLabels"
      :key="label.id"
      class="flex items-center min-h-8 gap-2"
    >
      <Icon icon="i-lucide-tag" class="size-3 shrink-0 text-n-slate-11" />
      <span class="min-w-0 truncate text-body-main text-n-slate-12">{{
        label.title
      }}</span>
      <span class="text-label-small text-n-slate-11">{{
        contactCounts[label.id] ?? '…'
      }}</span>
      <Button
        v-if="countErrors[label.id]"
        intent="link"
        size="sm"
        :label="t('CAMPAIGN.WHATSAPP.FORM.ACCOUNT_INFORMATION.RETRY')"
        @click="fetchContactCount(label)"
      />
      <div class="flex items-center gap-2 ms-auto shrink-0">
        <AudienceLabelContacts :label="label" />
        <Button
          v-tooltip.bottom="
            t('CAMPAIGN.WHATSAPP.FORM.AUDIENCE.REMOVE_LABEL', {
              label: label.title,
            })
          "
          intent="tertiary"
          size="sm"
          icon="i-lucide-x"
          :aria-label="
            t('CAMPAIGN.WHATSAPP.FORM.AUDIENCE.REMOVE_LABEL', {
              label: label.title,
            })
          "
          @click="removeLabel(label.id)"
        />
      </div>
    </div>
    <div
      class="flex flex-col gap-1.5"
      aria-live="polite"
      :aria-busy="isLoading"
    >
      <div class="flex items-center justify-between gap-2 min-h-5">
        <p
          v-if="audiencePreview?.delivery?.complete"
          class="mb-0 text-body-main text-n-slate-12"
        >
          {{
            t('CAMPAIGN.WHATSAPP.FORM.AUDIENCE.RECEIVABLE', {
              count: audiencePreview.delivery.receivable,
              total: audiencePreview.total,
            })
          }}
        </p>
        <p
          v-else-if="audiencePreview?.delivery"
          class="mb-0 text-body-main text-n-slate-12"
        >
          {{ progressText }}
        </p>
        <p
          v-if="isLoading && audiencePreview?.delivery?.complete"
          class="mb-0 shrink-0 text-label-small text-n-slate-11"
        >
          {{ t('CAMPAIGN.WHATSAPP.FORM.AUDIENCE.UPDATING') }}
        </p>
      </div>
      <div
        v-for="omission in audiencePreview?.delivery?.omissions ?? []"
        :key="omission.field"
        class="flex items-center gap-2 text-label-small text-n-slate-11"
      >
        <span>{{
          omission.field === 'destination'
            ? t('CAMPAIGN.WHATSAPP.FORM.AUDIENCE.NO_DESTINATION', {
                count: omission.count,
              })
            : t('CAMPAIGN.WHATSAPP.FORM.AUDIENCE.MISSING_FIELD', {
                count: omission.count,
                field: fieldName(omission.field).toLocaleLowerCase(),
              })
        }}</span>
        <AudienceLabelContacts
          :label="{ title: fieldName(omission.field) }"
          :contact-preview="{
            payload: omission.contacts,
            meta: { count: omission.count },
          }"
        />
      </div>
    </div>
    <div
      v-if="hasError"
      role="alert"
      class="flex items-center flex-wrap gap-2 text-label-small text-n-ruby-11"
    >
      <span>{{ t('CAMPAIGN.WHATSAPP.FORM.AUDIENCE.ERROR') }}</span>
      <Button
        intent="secondary"
        size="sm"
        :label="t('CAMPAIGN.WHATSAPP.FORM.ACCOUNT_INFORMATION.RETRY')"
        @click="emit('retry')"
      />
    </div>
  </div>
  <p v-else class="mb-0 text-body-main text-n-slate-11">
    {{ t('CAMPAIGN.WHATSAPP.FORM.AUDIENCE.EMPTY_STATE') }}
  </p>
</template>
