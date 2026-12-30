<script setup>
import { NATIVE_SCROLLBAR_CLASS } from 'dashboard/helper/nativeScrollbar';
/**
 * This component handles parsing and sending WhatsApp message templates.
 * It works as follows:
 * 1. Displays the template text with variable placeholders.
 * 2. Edits variable values inside the template message.
 * 3. Validates that all variables are filled before sending.
 * 4. Replaces placeholders with user-provided values.
 * 5. Emits events to send the processed message or reset the template.
 */
import {
  ref,
  computed,
  onMounted,
  onBeforeUnmount,
  onDeactivated,
  watch,
} from 'vue';
import { useVuelidate } from '@vuelidate/core';
import { requiredIf } from '@vuelidate/validators';
import { useI18n } from 'vue-i18n';
import { useMapGetter } from 'dashboard/composables/store';
import InboxesAPI from 'dashboard/api/inboxes';
import VariablesAPI from 'dashboard/api/variables';
import { useAbortableRequest } from 'dashboard/composables/useAbortableRequest';

import { isWhatsAppComplete } from '@chatwoot/utils';
import Input from 'dashboard/components-next/input/Input.vue';
import InlineInput from 'dashboard/components-next/inline-input/InlineInput.vue';
import NextButton from 'dashboard/components-next/button/Button.vue';
import {
  headerMediaAccept,
  headerMediaMaxMegabytes,
  isUploadedHeaderMedia,
  validateHeaderMediaFile,
  withoutUploadedMedia,
} from 'dashboard/helper/templateHeaderMedia';
import EditableBody from './send-center/EditableBody.vue';
import EditableTemplateButton from './send-center/EditableTemplateButton.vue';
import { templateFieldLabel } from './send-center/helpers';
import { useTemplateBindings } from 'dashboard/composables/useTemplateBindings';
import {
  bindingForExpression,
  variableLabel,
} from 'dashboard/components-next/variable/variablePresentation';
import VariablePreviewDiagnostics from 'dashboard/components-next/variable/VariablePreviewDiagnostics.vue';
import { VARIABLE_EXAMPLES } from 'dashboard/components-next/variable/variableExamples';
import { attachmentName } from 'dashboard/components-next/message/media/attachment';
import { formatLiquidVariable } from 'dashboard/helper/liquidVariablesHelper';
import {
  buildTemplateParameters,
  buildTemplateButtonsSnapshot,
  allKeysRequired,
  DEFAULT_LANGUAGE,
  DEFAULT_CATEGORY,
  COMPONENT_TYPES,
  MEDIA_FORMATS,
  findComponentByType,
  renderTemplatePreview,
} from 'dashboard/helper/templateHelper';

const props = defineProps({
  variableFilter: { type: Function, default: () => true },
  compact: { type: Boolean, default: false },
  template: {
    type: Object,
    default: () => ({}),
    validator: value => {
      if (!value || typeof value !== 'object') return false;
      if (!value.components || !Array.isArray(value.components)) return false;
      return true;
    },
  },
  variableSurface: { type: String, default: 'message' },
  sendRenderedContent: {
    type: Boolean,
    default: false,
  },
  // The values already chosen ({ body: { 1: '...' }, header: { ... } }), e.g. the ones a Captain setting saved.
  modelValue: {
    type: Object,
    default: null,
  },
  // Variables the owner can insert into each field, as { key, label, description }; with none there is no button.
  variableOptions: {
    type: Array,
    default: () => [],
  },
  // The text a variable starts with when nothing was saved for it, by the variable's name
  // ({ nombre: '{{ contact.name }}' }): a named template picked in a Captain setting fills itself in.
  defaultValues: {
    type: Object,
    default: () => ({}),
  },
  // The records the Liquid of a default value is resolved with ({ contact, conversation, agent }): the field then
  // shows the value ("Ana") and the Liquid is what is sent while the agent leaves it alone. With none, the field
  // shows the Liquid itself.
  resolveContext: {
    type: Object,
    default: null,
  },
  // What each variable key is worth in the preview ({ 'appointment.date': 'jueves 1 de octubre' }), so the preview
  // shows sample values and not the raw {{ variable }}.
  previewValues: {
    type: Object,
    default: null,
  },
  // The inbox whose number uploads the header file. With none, or when it is not a WhatsApp Cloud inbox, only the
  // link can be given.
  mediaInboxId: {
    type: [Number, String],
    default: null,
  },
});

const emit = defineEmits([
  'mediaUploadState',
  'sendMessage',
  'resetTemplate',
  'back',
  'update:modelValue',
]);

const { t, te } = useI18n();
const { bindings, status: catalogStatus } = useTemplateBindings(
  () => props.variableSurface
);

const pickerEligible = binding => {
  if (!props.variableFilter(binding)) return false;
  if (
    props.resolveContext &&
    !props.resolveContext.conversation &&
    binding.requiresContext.includes('conversation')
  )
    return false;
  if (props.variableSurface === 'captain')
    return props.variableOptions.some(option => option.key === binding.key);
  return true;
};

const processedParams = ref({});
const variableKeys = computed(() => {
  const params = buildTemplateParameters(props.template);
  return {
    header: Object.keys(params.header || {}),
    body: Object.keys(params.body || {}),
  };
});
const activeField = ref('');
const previewRoot = ref(null);
const focusField = (section, key) => {
  activeField.value = `${section}.${key}`;
  const fields = previewRoot.value?.querySelectorAll(
    `[data-template-section=${section}] textarea[data-template-field]`
  );
  fields?.[variableKeys.value[section]?.indexOf(key)]?.focus();
};
// The fields the agent typed in: the others keep the Liquid they started with.
const edited = ref({});

const languageLabel = computed(() => {
  return `${t('WHATSAPP_TEMPLATES.PARSER.LANGUAGE')}: ${props.template.language || DEFAULT_LANGUAGE}`;
});

const categoryLabel = computed(() => {
  return `${t('WHATSAPP_TEMPLATES.PARSER.CATEGORY')}: ${t(`WHATSAPP_TEMPLATES.SEND_CENTER.CATEGORY.${props.template.category || DEFAULT_CATEGORY}`)}`;
});

const headerComponent = computed(() => {
  return findComponentByType(props.template, COMPONENT_TYPES.HEADER);
});

const bodyComponent = computed(() => {
  return findComponentByType(props.template, COMPONENT_TYPES.BODY);
});

const bodyText = computed(() => {
  return bodyComponent.value?.text || '';
});

const headerText = computed(() => {
  return headerComponent.value?.format === 'TEXT'
    ? headerComponent.value?.text || ''
    : '';
});

const buttonLabel = index => {
  const button = findComponentByType(props.template, COMPONENT_TYPES.BUTTONS)
    .buttons[index];
  return t(
    `WHATSAPP_TEMPLATES.PARSER.${button.type === 'COPY_CODE' ? 'BUTTON_CODE' : 'BUTTON_LINK'}`,
    { name: button.text }
  );
};

const fieldLabel = (key, index) =>
  templateFieldLabel(
    key,
    index,
    bindings.value,
    props.template.variable_bindings,
    t,
    te
  );
const advanceField = input => {
  const fields = [
    ...previewRoot.value.querySelectorAll('textarea[data-template-field]'),
  ];
  fields[fields.indexOf(input) + 1]?.focus();
};

const hasMediaHeader = computed(() =>
  MEDIA_FORMATS.includes(headerComponent.value?.format)
);

const formatType = computed(() => {
  const format = headerComponent.value?.format;
  return format
    ? t(`WHATSAPP_TEMPLATES.SEND_CENTER.MEDIA_FORMATS.${format}`)
    : '';
});

const isDocumentTemplate = computed(() => {
  return headerComponent.value?.format?.toLowerCase() === 'document';
});

const hasBodyVariables = computed(() => {
  return bodyText.value?.match(/{{([^}]+)}}/g) !== null;
});

const hasTextHeaderVariables = computed(() => {
  return headerText.value?.match(/{{([^}]+)}}/g) !== null;
});

const hasVariables = computed(
  () => hasBodyVariables.value || hasTextHeaderVariables.value
);

const LIQUID_VARIABLE = /{{\s*([\w.]+)\s*}}/g;
const resolvedDefaults = ref({});
const fieldOptions = computed(() =>
  bindings.value
    .filter(
      (binding, index, all) =>
        all.findIndex(option => option.id === binding.id) === index
    )
    .filter(pickerEligible)
    .map(binding => ({
      ...binding,
      label: variableLabel(binding, t, te),
      value: props.resolveContext
        ? Object.entries(resolvedDefaults.value).find(([expression]) =>
            bindingForExpression(expression, [binding])
          )?.[1].value
        : variableLabel(binding, t, te),
    }))
    .filter(option => option.value !== undefined)
);

const previewFailed = ref(false);
const {
  run: runPreview,
  abort: abortPreview,
  isPending: isPreviewPending,
} = useAbortableRequest();

const resolveDefault = value => resolvedDefaults.value[value]?.value;

// With preview values, {{ contact.name }} in a field shows its sample ("Ana Pérez") in the preview.
const withSamples = values =>
  Object.fromEntries(
    Object.entries(values || {}).map(([key, value]) => [
      key,
      props.previewValues || !props.resolveContext
        ? String(value ?? '').replace(
            LIQUID_VARIABLE,
            (match, name) =>
              (props.previewValues || VARIABLE_EXAMPLES)[name] ?? match
          )
        : value,
    ])
  );

// What a field shows: the value of an untouched default (its Liquid resolved for this contact), else what is stored.
const displayValue = (component, key) => {
  const value = processedParams.value[component]?.[key] ?? '';
  if (!props.resolveContext) return value;
  const resolved = resolveDefault(value);
  return resolved === undefined ? value : resolved;
};

const setValue = (component, key, value) => {
  processedParams.value[component][key] = value;
  edited.value[`${component}.${key}`] = true;
};

const displayed = component =>
  Object.fromEntries(
    Object.keys(processedParams.value[component] || {}).map(key => [
      key,
      displayValue(component, key),
    ])
  );

const fieldValues = component => {
  const values = displayed(component);
  if (props.resolveContext) return withSamples(values);
  return Object.fromEntries(
    Object.entries(values).map(([key, value]) => [
      key,
      String(value).replace(LIQUID_VARIABLE, expression => {
        const binding = bindingForExpression(expression, bindings.value);
        return binding ? variableLabel(binding, t, te) : '';
      }),
    ])
  );
};

const renderedHeader = computed(() => {
  return renderTemplatePreview(
    headerText.value,
    withSamples(displayed('header'))
  );
});

const renderedTemplate = computed(() => {
  return renderTemplatePreview(bodyText.value, withSamples(displayed('body')));
});

const v$ = useVuelidate(
  {
    processedParams: {
      requiredIfKeysPresent: requiredIf(hasVariables),
      allKeysRequired,
    },
  },
  { processedParams }
);

// A default whose value is empty for this contact (no email) is not filled in: the agent has to type it.
// What a variable starts with: the choice saved with the template (variable_bindings), else the table of names.
const defaultLiquidFor = key => {
  const saved = props.template?.variable_bindings?.[key];
  return saved ? formatLiquidVariable(saved) : props.defaultValues[key];
};

const defaultFor = liquid => {
  const resolved = props.resolveContext ? resolveDefault(liquid) : undefined;
  return resolved === '' ? '' : liquid;
};

// Variables whose default came out empty for this contact: the field says why it is empty (see the README policy table).
const missing = ref({});
const isMissing = (component, key) =>
  !edited.value[`${component}.${key}`] &&
  (Boolean(missing.value[`${component}.${key}`]) ||
    ['missing', 'unavailable', 'invalid'].includes(
      resolvedDefaults.value[processedParams.value[component]?.[key]]?.status
    )) &&
  (!displayValue(component, key) ||
    resolvedDefaults.value[processedParams.value[component]?.[key]]?.status ===
      'unavailable');
const missingMessage = (component, key) => {
  const result =
    resolvedDefaults.value[processedParams.value[component]?.[key]];
  if (!edited.value[`${component}.${key}`] && result?.status === 'unavailable')
    return t('VARIABLE_PICKER.UNAVAILABLE');
  return isMissing(component, key)
    ? t('WHATSAPP_TEMPLATES.PARSER.NO_VALUE')
    : '';
};

// Completeness validation is shared with the mobile app via @chatwoot/utils.
const isFormInvalid = computed(
  () =>
    !isWhatsAppComplete(props.template, processedParams.value) ||
    isPreviewPending.value ||
    previewFailed.value ||
    ['header', 'body'].some(component =>
      Object.keys(processedParams.value[component] || {}).some(key =>
        isMissing(component, key)
      )
    )
);

const initializeTemplateParameters = () => {
  edited.value = {};
  missing.value = {};
  const built = buildTemplateParameters(props.template);
  ['header', 'body'].forEach(component => {
    if (built[component]) {
      built[component] = {
        ...props.modelValue?.[component],
        ...built[component],
      };
    }
    Object.keys(built[component] || {}).forEach(key => {
      const saved = props.modelValue?.[component]?.[key];
      if (saved !== undefined) built[component][key] = saved;
      else if (!built[component][key] && defaultLiquidFor(key)) {
        built[component][key] = defaultFor(defaultLiquidFor(key));
        if (!built[component][key]) missing.value[`${component}.${key}`] = true;
      }
    });
  });
  Object.entries(props.modelValue?.buttons || {}).forEach(([index, button]) => {
    if (button && built.buttons?.[index]) built.buttons[index] = { ...button };
  });
  processedParams.value = built;
};

const insertVariable = (component, key, liquid) => {
  const current = processedParams.value[component][key] || '';
  processedParams.value[component][key] =
    `${current}${current ? ' ' : ''}${liquid}`;
};

const updateMediaUrl = value => {
  // A link typed by hand replaces the uploaded file.
  processedParams.value.header = {
    ...withoutUploadedMedia(processedParams.value.header),
    media_url: value,
  };
};

const getInboxById = useMapGetter('inboxes/getInboxById');
const canUploadMedia = computed(
  () =>
    hasMediaHeader.value &&
    !!props.mediaInboxId &&
    getInboxById.value(props.mediaInboxId)?.provider === 'whatsapp_cloud'
);

const mediaFileInput = ref(null);
const mediaError = ref('');
const {
  run: runMediaUpload,
  abort: abortMediaUpload,
  isPending: isUploadingMedia,
} = useAbortableRequest();
watch(isUploadingMedia, value => emit('mediaUploadState', value), {
  flush: 'sync',
});
const cancelMediaUpload = () => {
  abortMediaUpload();
  mediaError.value = '';
};
onBeforeUnmount(cancelMediaUpload);
onDeactivated(cancelMediaUpload);
watch(() => props.mediaInboxId, cancelMediaUpload);
const uploadedMedia = computed(() =>
  isUploadedHeaderMedia(processedParams.value.header) ||
  (canUploadMedia.value && processedParams.value.header?.media_url)
    ? processedParams.value.header
    : null
);
const isImageUpload = computed(
  () => uploadedMedia.value && uploadedMedia.value.media_type === 'image'
);
const mediaName = computed(
  () =>
    attachmentName({
      fileName: processedParams.value.header?.media_name?.split(/[\\/]/).pop(),
      dataUrl: processedParams.value.header?.media_url,
    }) || formatType.value
);
const mediaLimitsHint = computed(() => {
  const format = headerComponent.value?.format?.toUpperCase();
  return t(`WHATSAPP_TEMPLATES.PARSER.MEDIA_HINT_${format}`, {
    max: headerMediaMaxMegabytes(format),
  });
});

const chooseMediaFile = () => mediaFileInput.value?.click();

const uploadMedia = async file => {
  const format = headerComponent.value?.format;
  mediaError.value = '';
  const invalid = validateHeaderMediaFile(format, file);
  if (invalid) {
    mediaError.value = t(`WHATSAPP_TEMPLATES.PARSER.MEDIA_ERROR_${invalid}`, {
      max: headerMediaMaxMegabytes(format),
    });
    return;
  }
  try {
    const response = await runMediaUpload(signal =>
      InboxesAPI.uploadTemplateMedia(
        props.mediaInboxId,
        {
          format: format.toUpperCase(),
          file,
        },
        { signal }
      )
    );
    if (!response) return;
    processedParams.value.header = {
      ...processedParams.value.header,
      ...response.data,
    };
  } catch (error) {
    const reason = error?.response?.data?.error;
    const known = ['invalid_type', 'too_large', 'empty'].includes(reason);
    mediaError.value = t(
      `WHATSAPP_TEMPLATES.PARSER.MEDIA_ERROR_${known ? reason.toUpperCase() : 'UPLOAD_FAILED'}`,
      { max: headerMediaMaxMegabytes(format) }
    );
  }
};

const onMediaFileChange = event => {
  const [file] = event.target.files || [];
  event.target.value = '';
  if (file) uploadMedia(file);
};

const removeUploadedMedia = () => {
  cancelMediaUpload();
  mediaError.value = '';
  processedParams.value.header = {
    ...withoutUploadedMedia(processedParams.value.header),
    media_url: '',
    media_name: '',
  };
};

const updateMediaName = value => {
  processedParams.value.header ??= {};
  processedParams.value.header.media_name = value;
};

const sendMessage = () => {
  v$.value.$touch();
  if (v$.value.$invalid || isFormInvalid.value) return;

  const { name, category, language, namespace } = props.template;
  const templateButtons = buildTemplateButtonsSnapshot(
    props.template,
    processedParams.value
  );

  const payload = {
    message: props.sendRenderedContent
      ? renderedTemplate.value
      : bodyText.value,
    pendingMessageContent: renderedTemplate.value,
    templateParams: {
      name,
      category,
      language,
      namespace,
      content_mode: props.sendRenderedContent ? 'rendered' : 'raw_template',
      processed_params: processedParams.value,
    },
  };

  if (templateButtons.length) {
    payload.contentAttributes = { template_buttons: templateButtons };
  }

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
  () => props.modelValue,
  value => {
    if (JSON.stringify(value) !== JSON.stringify(processedParams.value)) {
      cancelMediaUpload();
      initializeTemplateParameters();
    }
  },
  { deep: true }
);

watch(
  () => props.template,
  () => {
    cancelMediaUpload();
    initializeTemplateParameters();
    v$.value.$reset();
  },
  { deep: true }
);

watch(
  processedParams,
  value => {
    if (props.modelValue !== null) emit('update:modelValue', value);
  },
  { deep: true }
);

watch(
  () => props.defaultValues,
  () => {
    ['header', 'body'].forEach(component => {
      Object.keys(processedParams.value[component] || {}).forEach(key => {
        if (
          !edited.value[`${component}.${key}`] &&
          !processedParams.value[component][key]
        ) {
          processedParams.value[component][key] = defaultLiquidFor(key) || '';
        }
      });
    });
  }
);

const previewInputs = computed(() => {
  const context = props.resolveContext;
  if (!context) return null;
  const record = {};
  if (context.conversation?.id)
    record.conversation_id = context.conversation.id;
  if (context.contact?.id) record.contact_id = context.contact.id;
  if (props.mediaInboxId) record.inbox_id = Number(props.mediaInboxId);
  const texts = [
    ...['header', 'body'].flatMap(component =>
      Object.entries(processedParams.value[component] || {})
        .filter(
          ([key, value]) =>
            typeof value === 'string' &&
            (!edited.value[`${component}.${key}`] || value.includes('{{'))
        )
        .map(([, value]) => value)
    ),
    ...Object.values(processedParams.value.buttons || {})
      .filter(Boolean)
      .map(button => button.parameter),
  ];
  return { surface: 'message', contexts: [record], texts: [...new Set(texts)] };
});

watch(
  previewInputs,
  async payload => {
    resolvedDefaults.value = {};
    previewFailed.value = false;
    if (!payload?.texts.length) {
      abortPreview();
      return;
    }
    try {
      const response = await runPreview(signal =>
        VariablesAPI.preview(payload, signal)
      );
      if (!response) return;
      resolvedDefaults.value = Object.fromEntries(
        payload.texts.map((text, index) => [
          text,
          response.data.results[0][index],
        ])
      );
    } catch {
      previewFailed.value = true;
    }
  },
  { immediate: true }
);

const displayedButtons = computed(() =>
  Object.fromEntries(
    Object.entries(processedParams.value.buttons || {})
      .filter(([, button]) => button)
      .map(([index, button]) => [
        index,
        {
          ...button,
          parameter: props.resolveContext
            ? (resolveDefault(button.parameter) ?? button.parameter)
            : withSamples({ value: button.parameter }).value,
        },
      ])
  )
);

// Presentation hint only; sending still uses the existing completeness validator.
const invalidBodyKeys = computed(() =>
  Object.keys(processedParams.value.body || {}).filter(
    key => !displayValue('body', key) || isMissing('body', key)
  )
);
const invalidHeaderKeys = computed(() =>
  hasTextHeaderVariables.value
    ? Object.keys(processedParams.value.header || {}).filter(
        key => !displayValue('header', key) || isMissing('header', key)
      )
    : []
);
const missingField = computed(() => {
  if (invalidBodyKeys.value.length)
    return { section: 'body', key: invalidBodyKeys.value[0] };
  if (hasMediaHeader.value && !processedParams.value.header?.media_url)
    return { section: 'header', key: 'media_url' };
  if (invalidHeaderKeys.value.length)
    return { section: 'header', key: invalidHeaderKeys.value[0] };
  if (
    Object.values(processedParams.value.buttons || {}).some(
      button => !button.parameter
    )
  )
    return { section: 'buttons' };
  return null;
});

defineExpose({
  displayedButtons,
  invalidBodyKeys,
  invalidHeaderKeys,
  focusField,
  activeField,
  missingField,
  processedParams,
  hasVariables,
  hasMediaHeader,
  isDocumentTemplate,
  headerComponent,
  renderedHeader,
  renderedTemplate,
  isFormInvalid,
  v$,
  updateMediaUrl,
  updateMediaName,
  canUploadMedia,
  uploadMedia,
  removeUploadedMedia,
  cancelMediaUpload,
  mediaError,
  sendMessage,
  resetTemplate,
  goBack,
});
</script>

<template>
  <div>
    <div ref="previewRoot" data-template-preview>
      <slot
        name="preview"
        :header="renderedHeader"
        :body="renderedTemplate"
        :header-text="headerText"
        :header-values="withSamples(displayed('header'))"
        :header-sources="processedParams.header"
        :set-header-value="(key, value) => setValue('header', key, value)"
        :insert-header-variable="
          (key, expression) => insertVariable('header', key, expression)
        "
        :header-message="key => missingMessage('header', key)"
        :body-text="bodyText"
        :body-values="withSamples(displayed('body'))"
        :body-sources="processedParams.body"
        :invalid-body-keys="invalidBodyKeys"
        :set-body-value="(key, value) => setValue('body', key, value)"
        :insert-body-variable="
          (key, expression) => insertVariable('body', key, expression)
        "
        :body-message="key => missingMessage('body', key)"
        :variable-filter="pickerEligible"
        :variable-surface="variableSurface"
      >
        <div class="flex flex-col gap-4 p-4 mb-4 rounded-lg bg-n-alpha-black2">
          <div class="flex justify-between items-center">
            <h3 class="text-sm font-medium text-n-slate-12">
              {{ template.name }}
            </h3>
            <span class="text-xs text-n-slate-11">
              {{ languageLabel }}
            </span>
          </div>

          <div class="flex flex-col gap-2">
            <div class="rounded-md">
              <EditableBody
                v-if="headerText"
                data-template-section="header"
                class="mb-2 text-sm font-medium whitespace-pre-wrap text-n-slate-12"
                :text="headerText"
                :values="fieldValues('header')"
                :expressions="processedParams.header"
                :bindings="bindings"
                :catalog-status="catalogStatus"
                :system-variables="fieldOptions"
                :variables-status="catalogStatus"
                :label-for="fieldLabel"
                :invalid-keys="invalidHeaderKeys"
                :attempted="v$.$dirty"
                :autofocus="false"
                @change="(key, value) => setValue('header', key, value)"
                @select="
                  (key, expression) => setValue('header', key, expression)
                "
                @advance="advanceField"
              />
              <EditableBody
                data-template-section="body"
                class="text-sm whitespace-pre-wrap text-n-slate-12"
                :text="bodyText"
                :values="fieldValues('body')"
                :expressions="processedParams.body"
                :bindings="bindings"
                :catalog-status="catalogStatus"
                :system-variables="fieldOptions"
                :variables-status="catalogStatus"
                :label-for="fieldLabel"
                :invalid-keys="invalidBodyKeys"
                :attempted="v$.$dirty"
                :autofocus="false"
                @change="(key, value) => setValue('body', key, value)"
                @select="(key, expression) => setValue('body', key, expression)"
                @advance="advanceField"
              />
              <div
                v-if="processedParams.buttons && !$slots['button-fields']"
                class="mt-2 flex flex-col gap-2"
              >
                <EditableTemplateButton
                  v-for="index in Object.keys(processedParams.buttons).filter(
                    key => processedParams.buttons[key]
                  )"
                  :key="index"
                  :index="Number(index)"
                  :template="template"
                  :params="processedParams.buttons"
                  :values="displayedButtons"
                  :label-for="(_key, buttonIndex) => buttonLabel(buttonIndex)"
                  :system-variables="fieldOptions"
                  :variables-status="catalogStatus"
                  :bindings="bindings"
                  :catalog-status="catalogStatus"
                  :attempted="v$.$dirty"
                  @change="
                    (buttonIndex, value) =>
                      (processedParams.buttons[buttonIndex].parameter = value)
                  "
                  @advance="advanceField"
                />
              </div>
            </div>
          </div>

          <VariablePreviewDiagnostics
            :texts="[
              ...Object.values(processedParams.header || {}),
              ...Object.values(processedParams.body || {}),
              ...Object.values(processedParams.buttons || {}).map(
                button => button?.parameter
              ),
            ]"
            :surface="variableSurface"
            :outcome="variableSurface === 'captain' ? 'template' : 'empty'"
          />
          <div class="text-xs text-n-slate-11">
            {{ categoryLabel }}
          </div>
        </div>
      </slot>
    </div>
    <div
      v-if="
        hasVariables ||
        hasMediaHeader ||
        ($slots['body-fields'] && processedParams.buttons)
      "
      data-template-fields
      :class="[NATIVE_SCROLLBAR_CLASS, { 'flex flex-col gap-3': compact }]"
    >
      <p v-if="previewFailed" class="mb-2 text-sm text-n-ruby-11">
        {{ $t('WHATSAPP_TEMPLATES.PARSER.PREVIEW_FAILED') }}
      </p>

      <div v-if="hasMediaHeader" :class="{ 'mb-4': !compact }">
        <p
          :class="
            compact ? 'mb-1.5 text-heading-3' : 'mb-2.5 text-sm font-semibold'
          "
        >
          {{
            $t('WHATSAPP_TEMPLATES.PARSER.MEDIA_HEADER_LABEL', {
              type: formatType,
            }) || `${formatType} Header`
          }}
        </p>
        <div
          v-if="!canUploadMedia"
          data-testid="template-media-url"
          class="flex min-w-0 flex-wrap items-center gap-y-2"
          :class="{ 'mb-2.5': !compact }"
        >
          <Input
            :model-value="processedParams.header?.media_url || ''"
            type="url"
            class="min-w-0 flex-1"
            :placeholder="
              t('WHATSAPP_TEMPLATES.PARSER.MEDIA_URL_LABEL', {
                type: formatType,
              })
            "
            @update:model-value="updateMediaUrl"
          />
        </div>
        <div
          v-if="canUploadMedia"
          class="flex flex-col gap-1.5"
          :class="{ 'mb-2.5': !compact }"
        >
          <input
            ref="mediaFileInput"
            type="file"
            class="hidden"
            data-testid="template-media-input"
            :accept="headerMediaAccept(headerComponent?.format)"
            @change="onMediaFileChange"
          />
          <div
            v-if="uploadedMedia"
            class="flex items-center gap-2"
            :class="{ 'flex-wrap': compact }"
          >
            <img
              v-if="isImageUpload"
              :src="uploadedMedia.media_url"
              :alt="formatType"
              width="48"
              height="48"
              class="object-cover rounded-lg size-12"
            />
            <span
              v-else
              class="flex items-center justify-center size-12 shrink-0 rounded-lg bg-n-alpha-2"
              aria-hidden="true"
            >
              <span
                class="size-5 text-n-slate-11"
                :class="
                  uploadedMedia.media_type === 'video'
                    ? 'i-lucide-video'
                    : 'i-lucide-file-text'
                "
              />
            </span>
            <InlineInput
              v-if="isDocumentTemplate"
              :id="`template-document-name-${template.name}`"
              :model-value="mediaName"
              class="min-w-0 flex-1"
              custom-input-class="!text-sm ui-link focus:!outline focus:!outline-1 focus:!outline-n-brand"
              custom-label-class="sr-only"
              :label="t('WHATSAPP_TEMPLATES.PARSER.DOCUMENT_NAME_PLACEHOLDER')"
              @update:model-value="updateMediaName"
            />
            <div
              class="flex items-center gap-2 shrink-0"
              :class="{ 'ms-auto': compact }"
            >
              <NextButton
                type="button"
                size="sm"
                intent="secondary"
                :label="t('WHATSAPP_TEMPLATES.PARSER.MEDIA_CHANGE')"
                :disabled="isUploadingMedia"
                :is-loading="isUploadingMedia"
                data-testid="template-media-change"
                @click="chooseMediaFile"
              />
              <NextButton
                type="button"
                size="sm"
                intent="secondary"
                :label="t('WHATSAPP_TEMPLATES.PARSER.MEDIA_REMOVE')"
                @click="removeUploadedMedia"
              />
            </div>
          </div>
          <div v-else class="flex items-center gap-2">
            <NextButton
              type="button"
              size="sm"
              intent="secondary"
              icon="i-lucide-upload"
              :is-loading="isUploadingMedia"
              :disabled="isUploadingMedia"
              :label="
                isUploadingMedia
                  ? t('WHATSAPP_TEMPLATES.PARSER.MEDIA_UPLOADING')
                  : t('WHATSAPP_TEMPLATES.PARSER.MEDIA_UPLOAD')
              "
              @click="chooseMediaFile"
            />
            <NextButton
              v-if="isUploadingMedia"
              type="button"
              size="sm"
              intent="secondary"
              :label="t('WHATSAPP_TEMPLATES.PARSER.MEDIA_REMOVE')"
              @click="removeUploadedMedia"
            />
            <span class="text-xs text-n-slate-11">{{ mediaLimitsHint }}</span>
          </div>
          <p v-if="mediaError" class="mb-0 text-xs text-n-ruby-11">
            {{ mediaError }}
          </p>
        </div>
        <div
          v-if="
            isDocumentTemplate &&
            !uploadedMedia &&
            processedParams.header?.media_url
          "
          class="mt-1.5 flex min-w-0"
        >
          <InlineInput
            v-if="isDocumentTemplate"
            :id="`template-document-name-${template.name}`"
            :model-value="mediaName"
            class="min-w-0 flex-1"
            custom-input-class="!text-sm ui-link focus:!outline focus:!outline-1 focus:!outline-n-brand"
            custom-label-class="sr-only"
            :label="t('WHATSAPP_TEMPLATES.PARSER.DOCUMENT_NAME_PLACEHOLDER')"
            @update:model-value="updateMediaName"
          />
        </div>
      </div>

      <slot name="header-fields" />
      <slot name="body-fields" />
      <slot name="button-fields" />
      <p
        v-if="v$.$dirty && v$.$invalid"
        class="p-2.5 text-center rounded-md bg-n-ruby-9/20 text-n-ruby-9"
      >
        {{ $t('WHATSAPP_TEMPLATES.PARSER.FORM_ERROR_MESSAGE') }}
      </p>
    </div>

    <slot
      name="actions"
      :send-message="sendMessage"
      :reset-template="resetTemplate"
      :go-back="goBack"
      :is-valid="!v$.$invalid"
      :disabled="isFormInvalid"
    />
  </div>
</template>
