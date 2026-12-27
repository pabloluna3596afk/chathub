<script setup>
import { computed, nextTick, ref, useId, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';
import Popover from 'dashboard/components-next/popover/Popover.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import OverlayScrollbar from 'dashboard/components-next/scrollbar/OverlayScrollbar.vue';
import { CHAT_ACTION_MENU_SURFACE_CLASS } from 'dashboard/helper/chatActionMenu';
import { useResolveAttributesForm } from 'dashboard/composables/useResolveAttributesForm';
import ResolveAttributesFields from './ResolveAttributesFields.vue';

const props = defineProps({
  conversationId: { type: [Number, String], default: null },
});
const emit = defineEmits(['submit', 'close']);
const { t } = useI18n();
const form = useResolveAttributesForm();
const {
  context,
  values,
  errors,
  guard,
  groups,
  missingCount,
  complete,
  serverReasons,
} = form;
const popover = ref(null);
const dialog = ref(null);
const body = ref(null);
const anchor = ref(null);
const isOpen = ref(false);
const saving = ref(false);
const generalError = ref('');
const titleId = useId();
const resolving = computed(
  () => !context.value?.status || context.value.status === 'resolved'
);
const reasonText = detail => {
  if (detail.code === 'require_assignee_on_status')
    return t('BUSINESS_RULES.STATUS_ERRORS.missing_assignee');
  if (
    detail.code === 'require_reason_on_status' ||
    detail.code === 'missing_private_note' ||
    detail.code === 'require_private_note'
  )
    return t('BUSINESS_RULES.STATUS_ERRORS.missing_private_note');
  if (detail.code === 'forbid_status_if')
    return t('BUSINESS_RULES.STATUS_ERRORS.forbidden_label', {
      label: detail.label,
    });
  return (
    detail.reason || detail.error || t('BUSINESS_RULES.STATUS_ERRORS.generic')
  );
};
const reasons = computed(() =>
  [
    ...(guard.value.needsAssignee
      ? [t('BUSINESS_RULES.STATUS_ERRORS.missing_assignee')]
      : []),
    ...(guard.value.forbiddenLabels || []).map(label =>
      t('BUSINESS_RULES.STATUS_ERRORS.forbidden_label', { label })
    ),
    ...serverReasons.value.map(reasonText),
  ].filter(Boolean)
);
const title = computed(() => {
  if (missingCount.value)
    return t(
      'BUSINESS_RULES.CLOSURE.TITLE',
      { count: missingCount.value },
      missingCount.value
    );
  if (reasons.value.length) return t('BUSINESS_RULES.CLOSURE.BLOCKED_TITLE');
  return t('BUSINESS_RULES.CLOSURE.READY');
});
const actionLabel = computed(() =>
  resolving.value
    ? t('CONVERSATION.HEADER.RESOLVE_ACTION')
    : t('CONVERSATION_WORKFLOW.REQUIRED_ATTRIBUTES.MODAL.ACTIONS.CONTINUE')
);
const focusFirst = () =>
  body.value
    ?.querySelector('input, button:not(:disabled), [tabindex="0"]')
    ?.focus({ preventScroll: true });
const restoreFocus = () => anchor.value?.focus({ preventScroll: true });
const handleHide = (restore = false) => {
  if (!isOpen.value) return;
  isOpen.value = false;
  context.value?.cancel?.();
  if (restore === true) restoreFocus();
  emit('close');
};
const close = (restore = false) => {
  handleHide(restore);
  popover.value?.hide();
  dialog.value?.close();
};
const setError = async error => {
  generalError.value = '';
  const payload = error?.response?.data || {};
  const details = payload.errors?.status;
  if (details?.length) {
    form.addServerFields(details);
    await nextTick();
    focusFirst();
    return;
  }
  const fieldErrors = payload.errors || {};
  let matched = false;
  form.fields.value.forEach(field => {
    const message = fieldErrors[field.value] || fieldErrors[field.key];
    if (message) {
      errors[field.key] = Array.isArray(message)
        ? message.join(', ')
        : String(message);
      matched = true;
    }
  });
  if (!matched)
    generalError.value =
      payload.message || t('BUSINESS_RULES.CLOSURE.SAVE_ERROR');
};
const open = async (
  attributes = [],
  conversationValues = {},
  nextContext = {},
  contactValues = {}
) => {
  form.open(attributes, conversationValues, nextContext, contactValues);
  generalError.value = '';
  anchor.value =
    nextContext?.anchor ||
    [
      ...document.querySelectorAll(
        '[data-resolve-button-measure], [data-resolve-menu-anchor]'
      ),
    ].find(
      element =>
        element.getClientRects().length &&
        getComputedStyle(element).visibility !== 'hidden'
    );
  isOpen.value = true;
  await nextTick();
  if (!isOpen.value) return;
  if (resolving.value) await popover.value?.show();
  else dialog.value?.open();
  await nextTick();
  focusFirst();
};
const validateField = field => {
  if (!form.valid(field))
    errors[field.key] =
      field.regexCue || t('CUSTOM_ATTRIBUTES.VALIDATIONS.INVALID_INPUT');
};
const handleConfirm = async () => {
  if (!complete.value || saving.value) return;
  saving.value = true;
  generalError.value = '';
  const submittedContext = context.value;
  try {
    const payload = form.payload();
    if (submittedContext?.submit) await submittedContext.submit(payload);
    else emit('submit', payload);
    if (context.value !== submittedContext) return;
    form.saved();
    isOpen.value = false;
    popover.value?.hide();
    dialog.value?.close();
    restoreFocus();
  } catch (error) {
    if (context.value === submittedContext) await setError(error);
  } finally {
    saving.value = false;
  }
};
watch(
  () => props.conversationId,
  (value, previous) => {
    if (previous !== null && value !== previous) close();
  }
);
defineExpose({
  open,
  close,
  setError,
  fieldKey: attribute =>
    `${attribute.attributeModel || 'conversation'}__${attribute.value}`,
});
</script>

<template>
  <Popover
    v-if="resolving"
    ref="popover"
    :anchor="anchor"
    manual
    disable-mobile-view
    :gap="6"
    :show-content-border="false"
    :scroll-content="false"
    content-role="dialog"
    :labelledby="titleId"
    :close-on-scroll="false"
    reposition-on-scroll
    :surface-class="`${CHAT_ACTION_MENU_SURFACE_CLASS} w-72 max-w-[calc(100vw-1rem)]`"
    @hide="handleHide"
  >
    <template #content>
      <form
        data-resolution-form
        class="relative flex max-h-[inherit] min-h-0 flex-col gap-3.5 p-3.5"
        @submit.prevent="handleConfirm"
      >
        <h2
          :id="titleId"
          aria-live="polite"
          class="m-0 shrink-0 text-sm font-semibold leading-5 text-n-slate-12"
        >
          {{ title }}
        </h2>
        <div
          ref="body"
          class="-m-1 min-h-0 overflow-y-auto overscroll-contain p-1 [scrollbar-width:none]"
        >
          <ResolveAttributesFields
            :groups="groups"
            :values="values"
            :errors="errors"
            @update="form.setValue"
            @blur="validateField"
          />
          <p
            v-for="reason in reasons"
            :key="reason"
            role="alert"
            class="mb-0 text-[0.8125rem] leading-4 text-n-slate-12"
          >
            {{ reason }}
          </p>
          <p
            v-if="generalError"
            role="alert"
            class="mb-0 text-[0.8125rem] leading-4 text-n-ruby-9"
          >
            {{ generalError }}
          </p>
        </div>
        <OverlayScrollbar :target="body" />
        <Button
          type="submit"
          :label="actionLabel"
          intent="primary"
          size="sm"
          class="h-8 w-full shrink-0"
          :disabled="!complete"
          :is-loading="saving"
        />
      </form>
    </template>
  </Popover>
  <Dialog
    v-else
    ref="dialog"
    width="lg"
    body-scroll
    :title="t('CONVERSATION_WORKFLOW.REQUIRED_ATTRIBUTES.MODAL.TITLE')"
    :confirm-button-label="actionLabel"
    :disable-confirm-button="!complete"
    :is-loading="saving"
    @confirm="handleConfirm"
    @close="handleHide"
  >
    <div ref="body">
      <ResolveAttributesFields
        :groups="groups"
        :values="values"
        :errors="errors"
        @update="form.setValue"
        @blur="validateField"
      />
      <p
        v-for="reason in reasons"
        :key="reason"
        role="alert"
        class="text-sm text-n-slate-12"
      >
        {{ reason }}
      </p>
      <p v-if="generalError" role="alert" class="text-sm text-n-ruby-9">
        {{ generalError }}
      </p>
    </div>
  </Dialog>
</template>
