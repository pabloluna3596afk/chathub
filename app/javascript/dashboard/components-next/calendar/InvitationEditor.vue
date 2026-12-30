<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import CannedResponsePreview from 'dashboard/routes/dashboard/settings/canned/CannedResponsePreview.vue';
import googleCalendarIcon from 'dashboard/assets/images/integrations/google-calendar.svg';
import {
  INVITATION_TOKENS,
  unknownTokens,
  MAX_INVITATION_LENGTH,
} from 'dashboard/helper/invitationText';

const props = defineProps({
  modelValue: { type: String, default: '' },
  preview: { type: String, default: '' },
  previewTitle: { type: String, default: '' },
  previewRecipient: { type: String, default: '' },
  disabled: { type: Boolean, default: false },
  maxLength: { type: Number, default: MAX_INVITATION_LENGTH },
  sample: { type: Boolean, default: false },
});
const emit = defineEmits(['update:modelValue']);
const { t } = useI18n();
const unknown = computed(() => unknownTokens(props.modelValue));
const unknownMessage = computed(() =>
  t('CALENDAR_INVITATION.UNKNOWN', {
    tokens: unknown.value.join(', '),
  })
);
const bindings = computed(() =>
  INVITATION_TOKENS.map(name => ({
    id: `calendar_invitation.${name}`,
    name,
    label: t(`CALENDAR_INVITATION.VARIABLES.${name}`),
    expression: `{{${name}}}`,
    reference: { kind: 'system', path: `calendar_invitation.${name}` },
    scope: 'appointment',
    readable: true,
    writable: false,
  }))
);
</script>

<template>
  <CannedResponsePreview
    editable
    :content="modelValue"
    :preview-html="preview"
    :label="$t('CALENDAR_INVITATION.TEXT_LABEL')"
    :placeholder="$t('CALENDAR_INVITATION.TEXT_PLACEHOLDER')"
    :disabled="disabled"
    :max-length="maxLength"
    :error="unknown.length ? unknownMessage : ''"
    :variable-bindings="bindings"
    channel-type="Context::Default"
    data-testid="invitation-editor"
    @update:content="emit('update:modelValue', $event)"
  >
    <template #after-editor>
      <slot name="after-editor" />
    </template>
    <template #preview-header>
      <div
        class="flex items-center gap-3 border-b border-n-weak bg-n-alpha-2 px-4 py-3"
      >
        <img :src="googleCalendarIcon" alt="" class="size-6 shrink-0" />
        <div class="min-w-0">
          <p class="m-0 text-sm font-medium text-n-slate-12">
            {{
              previewTitle || $t('CALENDAR_INVITATION.MODAL.GOOGLE_INVITATION')
            }}
          </p>
          <p
            v-if="previewRecipient"
            class="m-0 break-words text-xs text-n-slate-11"
          >
            {{ previewRecipient }}
          </p>
        </div>
      </div>
    </template>
    <template v-if="sample" #preview-note>
      <p class="m-0 text-xs text-n-slate-11">
        {{ $t('CALENDAR_INVITATION.PREVIEW_NOTE') }}
      </p>
    </template>
  </CannedResponsePreview>
</template>
