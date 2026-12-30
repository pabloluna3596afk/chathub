<script setup>
import { NATIVE_SCROLLBAR_CLASS } from 'dashboard/helper/nativeScrollbar';
import { ref, computed, onMounted, useSlots, watch } from 'vue';
import { useVuelidate } from '@vuelidate/core';
import { requiredIf } from '@vuelidate/validators';
import { useI18n } from 'vue-i18n';
import {
  isTwilioComplete,
  isTwilioMediaTemplate,
  getTwilioMediaVariableKey,
  getTwilioMediaUrl,
  applyTwilioMediaFilename,
} from '@chatwoot/utils';

import Input from 'dashboard/components-next/input/Input.vue';
import ChatPreview from 'dashboard/components-next/whatsapp/send-center/ChatPreview.vue';
import EditableBody from 'dashboard/components-next/whatsapp/send-center/EditableBody.vue';
import VariablePreviewDiagnostics from 'dashboard/components-next/variable/VariablePreviewDiagnostics.vue';
import { templateFieldLabel } from 'dashboard/components-next/whatsapp/send-center/helpers';
import { useSystemVariables } from 'dashboard/components-next/whatsapp/send-center/useSystemVariables';
import { withVariableExamples } from 'dashboard/components-next/variable/variableExamples';
import { useResolvedVariableTexts } from 'dashboard/composables/useResolvedVariableTexts';
import { useTemplateBindings } from 'dashboard/composables/useTemplateBindings';
import {
  bindingForExpression,
  variableLabel,
} from 'dashboard/components-next/variable/variablePresentation';

const props = defineProps({
  resolveContext: { type: Object, default: null },
  inboxId: { type: Number, default: null },
  variableFilter: { type: Function, default: () => true },
  template: {
    type: Object,
    default: () => ({}),
    validator: value => {
      if (!value || typeof value !== 'object') return false;
      if (!value.friendly_name) return false;
      return true;
    },
  },
});

const emit = defineEmits(['sendMessage', 'resetTemplate', 'back']);

const VARIABLE_PATTERN = /{{([^}]+)}}/g;

const { t, te } = useI18n();
const slots = useSlots();
const { bindings, status: catalogStatus } = useTemplateBindings('message');

const processedParams = ref({});
const { results, failed, isPending } = useResolvedVariableTexts(
  computed(() => Object.values(processedParams.value)),
  computed(() => props.resolveContext),
  computed(() => props.inboxId)
);
const previewValue = value => {
  if (!props.resolveContext) return withVariableExamples(value);
  if (props.resolveContext.contact || props.resolveContext.conversation)
    return results.value[value]?.value ?? value;
  return String(value ?? '').replace(/\{\{[^{}]+\}\}/g, expression => {
    const binding = bindingForExpression(expression, bindings.value);
    return binding ? variableLabel(binding, t, te) : expression;
  });
};
const editor = ref(null);
const fieldHint = ref('');
const fieldLabel = (key, index) =>
  templateFieldLabel(
    key,
    index,
    bindings.value,
    props.template.variable_bindings,
    t,
    te
  );
const { options: systemVariables, status: variablesStatus } =
  useSystemVariables(
    computed(() => (slots.preview ? [] : bindings.value)),
    computed(() => props.resolveContext || {}),
    computed(() => props.inboxId)
  );
const advance = field => {
  const fields = [
    ...editor.value.$el.querySelectorAll('[data-template-field]'),
  ];
  fields[fields.indexOf(field) + 1]?.focus();
};
const previewValues = computed(() =>
  Object.fromEntries(
    Object.entries(processedParams.value).map(([key, value]) => [
      key,
      previewValue(value),
    ])
  )
);

const languageLabel = computed(() => {
  return `${t('CONTENT_TEMPLATES.PARSER.LANGUAGE')}: ${props.template.language || 'en'}`;
});

const categoryLabel = computed(() => {
  return `${t('CONTENT_TEMPLATES.PARSER.CATEGORY')}: ${t(`WHATSAPP_TEMPLATES.SEND_CENTER.CATEGORY.${(props.template.category || 'utility').toUpperCase()}`)}`;
});

const templateBody = computed(() => {
  return props.template.body || '';
});

// Media-template detection and variable extraction are shared with the mobile
// app via @chatwoot/utils.
const hasMediaTemplate = computed(() => isTwilioMediaTemplate(props.template));

const hasVariables = computed(() => {
  return templateBody.value?.match(VARIABLE_PATTERN) !== null;
});

const mediaVariableKey = computed(() =>
  getTwilioMediaVariableKey(props.template)
);

const hasMediaVariable = computed(() => mediaVariableKey.value !== null);

const templateMediaUrl = computed(() =>
  hasMediaTemplate.value ? getTwilioMediaUrl(props.template) : ''
);

const variablePattern = computed(() => {
  if (!hasVariables.value) return [];
  const matches = templateBody.value.match(VARIABLE_PATTERN) || [];
  return matches.map(match => match.replace(/[{}]/g, ''));
});

const renderedTemplate = computed(() => {
  let rendered = templateBody.value;
  if (processedParams.value && Object.keys(processedParams.value).length > 0) {
    // Replace variables in the format {{1}}, {{2}}, etc.
    rendered = rendered.replace(VARIABLE_PATTERN, (match, variable) => {
      const cleanVariable = variable.trim();
      return processedParams.value[cleanVariable] || match;
    });
  }
  return rendered;
});

// Completeness validation is shared with the mobile app via @chatwoot/utils.
const isFormInvalid = computed(
  () =>
    !isTwilioComplete(props.template, processedParams.value) ||
    isPending.value ||
    failed.value
);

const v$ = useVuelidate(
  {
    processedParams: {
      requiredIfKeysPresent: requiredIf(
        () => hasVariables.value || hasMediaVariable.value
      ),
    },
  },
  { processedParams }
);

const initializeTemplateParameters = () => {
  processedParams.value = {};

  if (hasVariables.value) {
    variablePattern.value.forEach(variable => {
      processedParams.value[variable] = '';
    });
  }

  if (hasMediaVariable.value && mediaVariableKey.value) {
    processedParams.value[mediaVariableKey.value] = '';
  }
};

const sendMessage = () => {
  v$.value.$touch();
  if (v$.value.$invalid || isFormInvalid.value) return;

  const { friendly_name, language } = props.template;

  // For media templates, reduce the media URL to a filename before sending.
  const processedParameters = applyTwilioMediaFilename(
    props.template,
    processedParams.value
  );

  const payload = {
    message: renderedTemplate.value,
    templateParams: {
      name: friendly_name,
      language,
      processed_params: processedParameters,
    },
  };
  emit('sendMessage', payload);
};

const resetTemplate = () => {
  emit('resetTemplate');
};

const goBack = () => {
  emit('back');
};

onMounted(initializeTemplateParameters);

watch(
  () => props.template,
  () => {
    initializeTemplateParameters();
    v$.value.$reset();
  },
  { deep: true }
);

const missingField = computed(() => {
  const key = Object.keys(processedParams.value).find(
    name => !processedParams.value[name]?.trim()
  );
  return key
    ? { section: key === mediaVariableKey.value ? 'header' : 'body', key }
    : null;
});
const invalidBodyKeys = computed(() =>
  variablePattern.value.filter(key => !processedParams.value[key]?.trim())
);

defineExpose({
  invalidBodyKeys,
  missingField,
  processedParams,
  hasVariables,
  hasMediaTemplate,
  renderedTemplate,
  isFormInvalid,
  v$,
  sendMessage,
  resetTemplate,
  goBack,
});
</script>

<template>
  <div>
    <slot
      name="preview"
      :body="renderedTemplate"
      :body-text="templateBody"
      :body-values="previewValues"
      :body-sources="processedParams"
      :invalid-body-keys="invalidBodyKeys"
      :set-body-value="(key, value) => (processedParams[key] = value)"
      :insert-body-variable="
        (key, expression) =>
          (processedParams[key] +=
            `${processedParams[key] ? ' ' : ''}${expression}`)
      "
    >
      <div data-template-preview class="flex min-w-0 flex-col gap-3 mb-4">
        <div class="flex justify-between items-center">
          <h3 class="text-sm font-medium text-n-slate-12">
            {{ template.friendly_name }}
          </h3>
          <span class="text-xs text-n-slate-11">
            {{ languageLabel }}
          </span>
        </div>

        <ChatPreview
          class="font-normal"
          :body="renderedTemplate"
          :field-hint="fieldHint"
        >
          <EditableBody
            ref="editor"
            class="text-sm whitespace-pre-wrap text-n-slate-12"
            :text="templateBody"
            :values="previewValues"
            :expressions="processedParams"
            :label-for="fieldLabel"
            :bindings="bindings"
            :catalog-status="catalogStatus"
            :system-variables="systemVariables"
            :variable-filter="variableFilter"
            :variables-status="variablesStatus"
            :attempted="v$.$dirty"
            @change="(key, value) => (processedParams[key] = value)"
            @select="(key, expression) => (processedParams[key] = expression)"
            @advance="advance"
            @hint="fieldHint = $event"
          />
        </ChatPreview>

        <div class="text-xs text-n-slate-11">
          {{ categoryLabel }}
        </div>
      </div>
    </slot>
    <div
      v-if="hasVariables || hasMediaVariable"
      data-template-fields
      :class="NATIVE_SCROLLBAR_CLASS"
    >
      <p v-if="failed" class="mb-2 text-sm text-n-ruby-11">
        {{ $t('WHATSAPP_TEMPLATES.PARSER.PREVIEW_FAILED') }}
      </p>
      <!-- Media URL for media templates -->
      <div v-if="hasMediaVariable" class="mb-4">
        <p class="mb-2.5 text-sm font-semibold">
          {{ $t('CONTENT_TEMPLATES.PARSER.MEDIA_URL_LABEL') }}
        </p>
        <div class="flex items-center mb-2.5">
          <Input
            v-model="processedParams[mediaVariableKey]"
            type="url"
            class="flex-1"
            :placeholder="
              templateMediaUrl ||
              t('CONTENT_TEMPLATES.PARSER.MEDIA_URL_PLACEHOLDER')
            "
          />
        </div>
      </div>

      <VariablePreviewDiagnostics :texts="Object.values(processedParams)" />
      <p
        v-if="v$.$dirty && (v$.$invalid || isFormInvalid)"
        class="p-2.5 text-center rounded-md bg-n-ruby-9/20 text-n-ruby-9"
      >
        {{ $t('CONTENT_TEMPLATES.PARSER.FORM_ERROR_MESSAGE') }}
      </p>
    </div>

    <slot
      name="actions"
      :send-message="sendMessage"
      :reset-template="resetTemplate"
      :go-back="goBack"
      :is-valid="!v$.$invalid && !isFormInvalid"
      :disabled="isFormInvalid"
    />
  </div>
</template>
