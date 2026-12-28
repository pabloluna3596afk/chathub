<script setup>
import { ref } from 'vue';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import WhatsAppBubble from 'dashboard/components-next/whatsapp/WhatsAppBubble.vue';

defineProps({
  confirmingDelete: Boolean,
  googleWillSend: Boolean,
  invitationExpanded: Boolean,
  readOnly: Boolean,
  viewing: Boolean,
  invitationOwn: Boolean,
  invitationPreview: { type: String, default: '' },
  googlePreviewOffReason: { type: String, default: '' },
  whatsappWillSend: Boolean,
  whatsappPreview: { type: Object, default: null },
  previewMode: { type: String, default: '' },
  templateLanguage: { type: String, default: '' },
  whatsappOffReason: { type: String, default: '' },
  sendWhatsappTemplate: Boolean,
  noticeMode: { type: String, default: '' },
});
defineEmits(['close', 'editGoogle']);
const dialog = ref(null);
defineExpose({
  open: () => dialog.value.open(),
  close: () => dialog.value.close(),
});
</script>

<template>
  <Dialog
    ref="dialog"
    compact
    :width="confirmingDelete ? 'md' : '2xl'"
    body-scroll
    :title="$t('CALENDAR_INVITATION.MODAL.PREVIEW')"
    :show-confirm-button="false"
    :cancel-button-label="$t('CITAS_SCREEN.CLOSE')"
    @close="$emit('close')"
  >
    <div
      class="grid gap-x-5 gap-y-3"
      :class="{ 'sm:grid-cols-2 sm:grid-rows-[auto_1fr]': !confirmingDelete }"
    >
      <section
        v-if="!confirmingDelete"
        class="flex min-w-0 flex-col gap-3 sm:row-span-2 sm:grid sm:grid-rows-subgrid"
        :class="{ 'opacity-50': !googleWillSend }"
        data-testid="google-preview-channel"
      >
        <div class="flex flex-col items-start gap-3">
          <h4 class="m-0 text-heading-3 text-n-slate-12">
            {{ $t('CALENDAR_INVITATION.MODAL.EMAIL_PREVIEW') }}
          </h4>
          <p class="m-0 text-xs text-n-slate-11">
            {{ $t('CALENDAR_INVITATION.MODAL.GOOGLE_EMAIL') }}
          </p>
          <Button
            type="button"
            intent="link"
            size="sm"
            :label="$t('CALENDAR_INVITATION.MODAL.EDIT_GOOGLE_MESSAGE')"
            :aria-expanded="invitationExpanded"
            data-testid="invitation-expand"
            :disabled="readOnly || viewing"
            @click="$emit('editGoogle')"
          />
          <p
            v-if="invitationOwn"
            class="m-0 text-xs text-n-slate-11"
            data-testid="invitation-custom"
          >
            {{ $t('CALENDAR_INVITATION.MODAL.CUSTOM') }}
          </p>
        </div>
        <div class="flex min-w-0 flex-col gap-3">
          <div
            v-dompurify-html="invitationPreview"
            data-testid="invitation-preview"
            class="m-0 w-full self-start break-words rounded-lg border border-n-weak p-3 text-sm text-n-slate-12 [&_p]:mb-3 [&_p:last-child]:mb-0 [&_a]:text-n-blue-11 [&_ul]:list-disc [&_ul]:ps-5 [&_ol]:list-decimal [&_ol]:ps-5"
          />
          <div
            v-if="!googleWillSend"
            class="flex flex-col gap-1 text-sm text-n-slate-11"
            data-testid="google-off-reason"
          >
            <p class="m-0">{{ $t('CALENDAR_INVITATION.MODAL.NOT_SENT') }}</p>
            <p class="m-0 text-xs">{{ googlePreviewOffReason }}</p>
          </div>
        </div>
      </section>
      <section
        class="flex min-w-0 flex-col gap-3 sm:row-span-2 sm:grid sm:grid-rows-subgrid"
        :class="{ 'opacity-50': !whatsappWillSend }"
        data-testid="whatsapp-preview-channel"
      >
        <div class="flex flex-col items-start gap-3">
          <h4 class="m-0 text-heading-3 text-n-slate-12">
            {{ $t('CALENDAR_INVITATION.MODAL.WHATSAPP_NOTICE') }}
          </h4>
          <p
            v-if="whatsappPreview"
            class="m-0 text-xs text-n-slate-11"
            data-testid="whatsapp-mode"
          >
            {{
              previewMode === 'free'
                ? $t('CALENDAR_INVITATION.MODAL.FREE_TEXT')
                : $t('CALENDAR_INVITATION.MODAL.META_APPROVED', {
                    language: templateLanguage,
                  })
            }}
          </p>
        </div>
        <div class="flex min-w-0 flex-col gap-3">
          <WhatsAppBubble v-if="whatsappPreview" v-bind="whatsappPreview" />
          <div
            v-if="!whatsappWillSend"
            class="flex flex-col gap-1 text-sm text-n-slate-11"
            data-testid="whatsapp-off-reason"
          >
            <p class="m-0">{{ $t('CALENDAR_INVITATION.MODAL.NOT_SENT') }}</p>
            <p class="m-0 text-xs">{{ whatsappOffReason }}</p>
          </div>
          <p
            v-if="sendWhatsappTemplate && noticeMode === 'template'"
            class="m-0 text-xs text-n-slate-11"
          >
            {{ $t('CALENDAR_INVITATION.MODAL.META_COST') }}
          </p>
        </div>
      </section>
    </div>
    <template #footer>
      <div class="flex justify-end">
        <Button
          intent="secondary"
          :label="$t('CITAS_SCREEN.CLOSE')"
          type="button"
          @click="dialog.close()"
        />
      </div>
    </template>
  </Dialog>
</template>
