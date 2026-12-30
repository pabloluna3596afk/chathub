<script setup>
import { computed, ref, useId } from 'vue';
import WootMessageEditor from 'dashboard/components/widgets/WootWriter/Editor.vue';
import InsertVariableButton from 'dashboard/components-next/variable/InsertVariableButton.vue';
import { useI18n } from 'vue-i18n';
import { useAccount } from 'dashboard/composables/useAccount';
import { useTemplateBindings } from 'dashboard/composables/useTemplateBindings';
import {
  getEffectiveChannelType,
  resolveVariablesInMessage,
} from 'dashboard/helper/editorHelper';
import {
  CHANGE_TYPES,
  adaptCannedResponse,
} from 'dashboard/helper/cannedResponseHelper';
import { CHAT_SKIN } from 'dashboard/helper/chatSkin';
import FileCard from 'dashboard/components-next/message/media/FileCard.vue';
import MessageFormatter from 'shared/helpers/MessageFormatter';
import { variableExample } from 'dashboard/components-next/variable/variableExamples';
import VariablePreviewWarning from 'dashboard/components-next/variable/VariablePreviewWarning.vue';
import {
  unknownVariablesIn,
  withoutUnknownVariables,
} from 'dashboard/components-next/variable/variablePreview';

import Button from 'dashboard/components-next/button/Button.vue';
import ChannelIcon from 'dashboard/components-next/icon/ChannelIcon.vue';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import ChannelName from 'dashboard/routes/dashboard/settings/inbox/components/ChannelName.vue';

const props = defineProps({
  inboxes: { type: Array, default: () => [] },
  editable: Boolean,
  disabled: Boolean,
  label: { type: String, default: '' },
  placeholder: { type: String, default: '' },
  channelType: { type: String, default: 'Context::CannedResponse' },
  variableBindings: { type: Array, default: null },
  maxLength: { type: Number, default: null },
  error: { type: String, default: '' },
  previewHtml: { type: String, default: null },
  content: { type: String, default: '' },
  files: { type: Array, default: () => [] },
  inlineImages: { type: Array, default: () => [] },
});

const emit = defineEmits([
  'update:content',
  'toggleImageUpload',
  'inlineImageUploaded',
]);
const editor = ref(null);
const editorId = useId();
const insertVariable = expression => editor.value.insertVariable(expression);

const BLOCKING_CHANGES = [
  CHANGE_TYPES.IMAGE_BLOCKED,
  CHANGE_TYPES.FILE_BLOCKED,
  CHANGE_TYPES.ATTACHMENT_LIMIT,
];

const STATUS_DOT_CLASSES = {
  unchanged: 'bg-n-teal-9',
  adjusted: 'bg-n-amber-9',
  blocked: 'bg-n-ruby-9',
};

const { t } = useI18n();
const { currentAccount } = useAccount();
const { bindings, status } =
  props.variableBindings === null
    ? useTemplateBindings('message')
    : { bindings: computed(() => props.variableBindings) };
const unknown = computed(() =>
  !status || status.value === 'ready'
    ? unknownVariablesIn([props.content], bindings.value, true)
    : []
);

const selectedChannel = ref(null);
const showAllChanges = ref(false);

const channelOf = inbox =>
  getEffectiveChannelType(inbox.channel_type, inbox.medium);
const channels = computed(() =>
  props.inboxes.filter(
    (inbox, index, all) =>
      all.findIndex(item => channelOf(item) === channelOf(inbox)) === index
  )
);

const isImage = file => file.content_type.startsWith('image/');

const statusOf = changes => {
  if (changes.some(change => BLOCKING_CHANGES.includes(change.type))) {
    return 'blocked';
  }
  return changes.length ? 'adjusted' : 'unchanged';
};

const previews = computed(() => {
  const uploadedFiles = props.files.filter(file => file.signed_id);
  return channels.value.map(inbox => {
    const contextValues = {
      'account.name': currentAccount.value.name,
    };
    const variables = { ...contextValues };
    bindings.value.forEach(binding => {
      const value =
        contextValues[binding.reference.path] ?? variableExample(binding, t);
      [binding.key, ...binding.legacyPaths].forEach(key => {
        variables[key] = value;
      });
    });

    const preview = adaptCannedResponse(
      {
        content: withoutUnknownVariables(
          resolveVariablesInMessage(props.content, variables),
          unknown.value,
          true
        ),
        files: uploadedFiles,
        inline_images: props.inlineImages,
      },
      { channelType: inbox.channel_type, medium: inbox.medium }
    );
    return { ...preview, inbox, status: statusOf(preview.changes) };
  });
});

const preview = computed(
  () =>
    previews.value.find(
      item => channelOf(item.inbox) === selectedChannel.value
    ) ?? previews.value[0]
);

const formattedContent = computed(
  () => new MessageFormatter(preview.value.content).formattedMessage
);

const images = computed(() => preview.value.attachments.filter(isImage));

const documents = computed(() =>
  preview.value.attachments
    .filter(file => !isImage(file))
    .map(file => ({
      id: file.signed_id,
      fileName: file.filename,
      dataUrl: file.file_url,
      fileSize: file.byte_size,
      fileType: 'file',
      contentType: file.content_type,
    }))
);
const filesAfterText = computed(() =>
  preview.value.changes.some(change =>
    [CHANGE_TYPES.FILE_SEPARATE, CHANGE_TYPES.IMAGE_MOVED].includes(change.type)
  )
);

const isEmpty = computed(
  () => !preview.value.content.trim() && !preview.value.attachments.length
);

const statusLabel = computed(() => {
  const labels = {
    unchanged: t('CANNED_MGMT.PREVIEW.STATUS.UNCHANGED'),
    adjusted: t('CANNED_MGMT.PREVIEW.STATUS.ADJUSTED'),
    blocked: t('CANNED_MGMT.PREVIEW.STATUS.BLOCKED'),
  };
  return labels[preview.value.status];
});

const describeChange = ({ type, name }) => {
  const messages = {
    [CHANGE_TYPES.ATTACHMENT_LIMIT]: t('CANNED_MGMT.FILES.COMPOSITION_LIMIT'),
    [CHANGE_TYPES.BOLD]: t('CANNED_MGMT.PREVIEW.CHANGES.BOLD'),
    [CHANGE_TYPES.ITALIC]: t('CANNED_MGMT.PREVIEW.CHANGES.ITALIC'),
    [CHANGE_TYPES.CODE]: t('CANNED_MGMT.PREVIEW.CHANGES.CODE'),
    [CHANGE_TYPES.STRIKETHROUGH]: t(
      'CANNED_MGMT.PREVIEW.CHANGES.STRIKETHROUGH'
    ),
    [CHANGE_TYPES.QUOTE]: t('CANNED_MGMT.PREVIEW.CHANGES.QUOTE'),
    [CHANGE_TYPES.LINK]: t('CANNED_MGMT.PREVIEW.CHANGES.LINK'),
    [CHANGE_TYPES.LIST]: t('CANNED_MGMT.PREVIEW.CHANGES.LIST'),
    [CHANGE_TYPES.IMAGE_MOVED]: t('CANNED_MGMT.PREVIEW.CHANGES.IMAGE_MOVED'),
    [CHANGE_TYPES.IMAGE_ATTACHED]: t(
      'CANNED_MGMT.PREVIEW.CHANGES.IMAGE_ATTACHED'
    ),
    [CHANGE_TYPES.IMAGE_BLOCKED]: t(
      'CANNED_MGMT.PREVIEW.CHANGES.IMAGE_BLOCKED'
    ),
    [CHANGE_TYPES.FILE_SEPARATE]: t(
      'CANNED_MGMT.PREVIEW.CHANGES.FILE_SEPARATE'
    ),
    [CHANGE_TYPES.FILE_BLOCKED]: t('CANNED_MGMT.PREVIEW.CHANGES.FILE_BLOCKED', {
      fileName: name,
    }),
  };
  return messages[type];
};

const changes = computed(() => {
  const notes = preview.value.changes.map(change => ({
    message: describeChange(change),
    isBlocked: BLOCKING_CHANGES.includes(change.type),
  }));
  return [
    ...notes.filter(note => note.isBlocked),
    ...notes.filter(note => !note.isBlocked),
  ];
});

const visibleChanges = computed(() =>
  showAllChanges.value ? changes.value : changes.value.slice(0, 1)
);
</script>

<template>
  <div
    :class="editable ? 'flex min-w-0 flex-col gap-3.5 lg:flex-row' : 'contents'"
  >
    <div v-if="editable" class="flex min-w-0 flex-1 flex-col gap-3">
      <slot name="before-editor" />
      <div>
        <label :for="editorId" class="mb-1 block text-sm text-n-slate-12">{{
          label || t('CANNED_MGMT.ADD.FORM.CONTENT.LABEL')
        }}</label>
        <WootMessageEditor
          ref="editor"
          :model-value="content"
          :editor-id="editorId"
          class="rounded-lg border border-n-weak bg-n-alpha-2 [&_.ProseMirror-menubar]:!flex [&_.ProseMirror-menubar]:!h-auto [&_.ProseMirror-menubar]:!min-h-[2.75rem] [&_.ProseMirror-menubar]:!items-center [&_.ProseMirror-menubar]:!gap-1 [&_.ProseMirror-menubar]:!overflow-y-hidden [&_.ProseMirror-menubar]:!max-w-full [&_.ProseMirror-menubar]:!flex-nowrap [&_.ProseMirror-menubar]:!overflow-x-auto [&_.ProseMirror-menubar]:!whitespace-nowrap [&_.ProseMirror-menubar]:!p-2 [&_.ProseMirror-menuitem]:!m-0 [&_.ProseMirror-menuitem]:!size-7 [&_.ProseMirror-menuitem]:!shrink-0 [&_.ProseMirror-icon]:!box-border [&_.ProseMirror-icon]:!size-7 [&_.ProseMirror-icon]:!p-1.5 [&_.ProseMirror-woot-style]:!min-h-[10rem] [&_.ProseMirror-woot-style]:!max-h-[14rem] [&_.ProseMirror-woot-style]:!px-3 [&_.ProseMirror-woot-style]:!py-2.5 [&_.ProseMirror-woot-style]:!text-sm [&_.ProseMirror-woot-style]:!leading-6 [&_.ProseMirror-woot-style>:first-child]:!mt-0 [&_.ProseMirror-woot-style>:last-child]:!mb-0 [&_.ProseMirror-woot-style_ul]:!ps-5 [&_.ProseMirror-woot-style_ol]:!ps-5"
          :channel-type="channelType"
          :disabled="disabled"
          :focus-on-mount="false"
          enable-variables
          :variable-bindings="variableBindings"
          :enable-canned-responses="false"
          :placeholder="
            placeholder || t('CANNED_MGMT.ADD.FORM.CONTENT.PLACEHOLDER')
          "
          @update:model-value="emit('update:content', $event)"
          @toggle-image-upload="emit('toggleImageUpload', $event)"
          @inline-image-uploaded="emit('inlineImageUploaded', $event)"
        >
          <template #footer>
            <div
              class="flex flex-wrap items-center justify-between gap-2 px-2 pb-2"
            >
              <InsertVariableButton
                class="!w-auto"
                :bindings="variableBindings"
                @insert="insertVariable"
                @close="editor.focusEditorInputField(null)"
              />
              <span
                v-if="maxLength"
                class="text-xs text-n-slate-11"
                :class="{ 'text-n-ruby-11': content.length > maxLength }"
                >{{ content.length }} / {{ maxLength }}</span
              >
            </div>
          </template>
        </WootMessageEditor>
        <p v-if="error" role="alert" class="mb-0 mt-1 text-xs text-n-ruby-11">
          {{ error }}
        </p>
      </div>
      <slot name="after-editor" />
    </div>
    <div
      v-if="inboxes.length || previewHtml !== null"
      class="min-w-0 shrink-0 lg:sticky lg:top-0 lg:w-[44%] lg:self-start"
    >
      <div v-if="previewHtml !== null" class="flex flex-col gap-2">
        <span class="mb-0.5 text-heading-3 text-n-slate-12">{{
          t('CANNED_MGMT.PREVIEW.TITLE')
        }}</span>
        <div class="overflow-hidden rounded-xl border border-n-strong">
          <slot name="preview-header" />
          <div
            v-dompurify-html="previewHtml"
            class="prose prose-bubble min-w-0 break-words p-3 text-sm text-n-slate-12 [overflow-wrap:anywhere] [&_p:last-child]:mb-0"
            data-testid="invitation-preview"
          />
        </div>
        <slot name="preview-note" />
      </div>
      <div v-else class="flex flex-col gap-2">
        <span class="mb-0.5 text-heading-3 text-n-slate-12">
          {{ t('CANNED_MGMT.PREVIEW.TITLE') }}
        </span>
        <p class="m-0 text-xs text-n-slate-11">
          {{ t('CANNED_MGMT.PREVIEW.CONTEXT_HELP') }}
        </p>
        <div
          class="flex min-w-0 flex-col overflow-hidden rounded-xl border border-n-strong"
        >
          <div
            class="flex gap-1 overflow-x-auto border-b border-n-strong p-1.5"
          >
            <Button
              v-for="inbox in channels"
              :key="channelOf(inbox)"
              type="button"
              intent="tertiary"
              size="sm"
              class="shrink-0 !px-2.5"
              :class="{
                '!bg-n-blue-3 !text-n-blue-12 ring-1 ring-inset ring-n-blue-7':
                  channelOf(inbox) === channelOf(preview.inbox),
              }"
              :aria-pressed="channelOf(inbox) === channelOf(preview.inbox)"
              @click="selectedChannel = channelOf(inbox)"
            >
              <template #icon>
                <ChannelIcon :inbox="inbox" class="size-4 shrink-0" />
              </template>
              <ChannelName
                :channel-type="inbox.channel_type"
                :medium="inbox.medium"
              />
            </Button>
          </div>

          <div :key="preview.inbox.id" class="flex min-w-0 flex-col gap-3 p-3">
            <div class="flex items-center justify-between gap-3">
              <span
                v-if="!isEmpty && !unknown.length"
                class="flex min-w-0 items-center gap-1.5 text-xs text-n-slate-11"
              >
                <span
                  class="size-1.5 shrink-0 rounded-full"
                  :class="STATUS_DOT_CLASSES[preview.status]"
                />
                {{ statusLabel }}
              </span>
            </div>

            <VariablePreviewWarning :expressions="unknown" />
            <p v-if="isEmpty" class="mb-0 text-body-main text-n-slate-10">
              {{ t('CANNED_MGMT.PREVIEW.EMPTY') }}
            </p>
            <div
              v-else
              class="flex min-w-0 flex-col gap-2 rounded-xl rounded-ee-sm p-2 text-sm"
              :class="CHAT_SKIN.bubble.outgoing"
            >
              <div v-if="images.length" class="flex flex-wrap gap-2">
                <img
                  v-for="(image, index) in images"
                  :key="index"
                  :src="image.file_url"
                  :alt="image.filename"
                  class="max-h-48 max-w-full rounded-lg object-contain"
                />
              </div>
              <FileCard
                v-for="file in documents"
                :key="file.id"
                :attachment="file"
                :channel-type="preview.inbox.channel_type"
              />
              <div
                v-if="preview.content.trim()"
                v-dompurify-html="formattedContent"
                class="prose prose-bubble min-w-0 break-words px-1 py-1 !max-w-none [overflow-wrap:anywhere] [&_p:last-child]:mb-0"
                :class="{ 'order-first': filesAfterText }"
              />
            </div>
          </div>

          <div
            v-if="changes.length"
            class="flex flex-col items-start gap-2 p-3 border-t border-n-strong"
          >
            <ul class="flex flex-col w-full gap-1.5 m-0 list-none">
              <li
                v-for="change in visibleChanges"
                :key="change.message"
                class="flex items-start gap-1.5 text-label-small text-n-slate-11"
              >
                <Icon
                  :icon="
                    change.isBlocked
                      ? 'i-lucide-circle-x'
                      : 'i-lucide-triangle-alert'
                  "
                  class="flex-shrink-0 mt-px size-3.5"
                  :class="
                    change.isBlocked ? 'text-n-ruby-11' : 'text-n-amber-11'
                  "
                />
                {{ change.message }}
              </li>
            </ul>
            <Button
              v-if="changes.length > 1"
              type="button"
              intent="secondary"
              size="xs"
              trailing-icon
              class="ms-5"
              :aria-expanded="showAllChanges"
              :icon="
                showAllChanges ? 'i-lucide-chevron-up' : 'i-lucide-chevron-down'
              "
              :label="
                showAllChanges
                  ? t('CANNED_MGMT.PREVIEW.SHOW_LESS')
                  : t('CANNED_MGMT.PREVIEW.SHOW_MORE', {
                      count: changes.length - 1,
                    })
              "
              @click="showAllChanges = !showAllChanges"
            />
          </div>
        </div>
      </div>
    </div>
  </div>
</template>
