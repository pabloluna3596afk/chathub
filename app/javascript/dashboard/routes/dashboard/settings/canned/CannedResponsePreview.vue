<script setup>
import { computed, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import { useAccount } from 'dashboard/composables/useAccount';
import { useTemplateBindings } from 'dashboard/composables/useTemplateBindings';
import ComboBox from 'dashboard/components-next/combobox/ComboBox.vue';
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

import Button from 'dashboard/components-next/button/Button.vue';
import ChannelIcon from 'dashboard/components-next/icon/ChannelIcon.vue';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import ChannelName from 'dashboard/routes/dashboard/settings/inbox/components/ChannelName.vue';

const props = defineProps({
  inboxes: { type: Array, required: true },
  content: { type: String, required: true },
  files: { type: Array, required: true },
  inlineImages: { type: Array, default: () => [] },
});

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

const { t, te } = useI18n();
const { currentAccount } = useAccount();
const { bindings } = useTemplateBindings('message');

const selectedInbox = ref(null);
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
const activeChannel = computed(
  () =>
    channels.value.find(inbox => channelOf(inbox) === selectedChannel.value) ??
    channels.value[0]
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
  return props.inboxes.map(inbox => {
    const contextValues = {
      'account.name': currentAccount.value.name,
      'inbox.name': inbox.name,
      'inbox.id': inbox.id,
    };
    const variables = { ...contextValues };
    bindings.value.forEach(binding => {
      const aliasKey = `VARIABLE_PICKER.LABELS.${binding.name}`;
      const pathKey = `VARIABLES.LABELS.${binding.reference.path}`;
      let label = binding.label;
      if (te(aliasKey)) label = t(aliasKey);
      else if (te(pathKey)) label = t(pathKey);
      const value = contextValues[binding.reference.path] ?? label;
      [binding.key, ...binding.legacyPaths].forEach(key => {
        variables[key] = value;
      });
    });

    const preview = adaptCannedResponse(
      {
        content: resolveVariablesInMessage(props.content, variables),
        files: uploadedFiles,
        inline_images: props.inlineImages,
      },
      { channelType: inbox.channel_type, medium: inbox.medium }
    );
    return { ...preview, inbox, status: statusOf(preview.changes) };
  });
});

const channelPreviews = computed(() =>
  previews.value.filter(
    item => channelOf(item.inbox) === channelOf(activeChannel.value)
  )
);
const preview = computed(
  () =>
    channelPreviews.value.find(item => item.inbox.id === selectedInbox.value) ??
    channelPreviews.value[0]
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
  <div class="min-w-0 shrink-0 lg:sticky lg:top-0 lg:w-[44%] lg:self-start">
    <div class="flex flex-col gap-2">
      <span class="mb-0.5 text-heading-3 text-n-slate-12">
        {{ t('CANNED_MGMT.PREVIEW.TITLE') }}
      </span>
      <p class="m-0 text-xs text-n-slate-11">
        {{ t('CANNED_MGMT.PREVIEW.CONTEXT_HELP') }}
      </p>
      <div
        class="flex min-w-0 flex-col overflow-hidden rounded-xl border border-n-strong"
      >
        <div class="flex gap-1 overflow-x-auto border-b border-n-strong p-1.5">
          <Button
            v-for="inbox in channels"
            :key="channelOf(inbox)"
            type="button"
            intent="tertiary"
            size="sm"
            class="shrink-0 !px-2.5"
            :class="{
              '!bg-n-blue-3 !text-n-blue-12 ring-1 ring-inset ring-n-blue-7':
                inbox === activeChannel,
            }"
            :aria-pressed="inbox === activeChannel"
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
        <div
          v-if="channelPreviews.length > 1"
          class="border-b border-n-strong p-1.5"
        >
          <ComboBox
            :model-value="preview.inbox.id"
            :options="
              channelPreviews.map(({ inbox }) => ({
                value: inbox.id,
                label: inbox.name,
              }))
            "
            :aria-label="t('CANNED_MGMT.PREVIEW.INBOX')"
            :placeholder="t('CANNED_MGMT.PREVIEW.INBOX')"
            :allow-deselect="false"
            teleport
            @update:model-value="selectedInbox = $event"
          >
            <template #trigger="{ toggle, open }">
              <Button
                type="button"
                intent="tertiary"
                size="sm"
                class="w-full !justify-start"
                :aria-label="t('CANNED_MGMT.PREVIEW.INBOX')"
                aria-haspopup="listbox"
                :aria-expanded="open"
                @click="toggle"
              >
                <ChannelIcon :inbox="preview.inbox" class="size-4 shrink-0" />
                <span class="min-w-0 flex-1 truncate text-start">{{
                  preview.inbox.name
                }}</span>
                <Icon icon="i-lucide-chevron-down" class="size-4 shrink-0" />
              </Button>
            </template>
          </ComboBox>
        </div>

        <div :key="preview.inbox.id" class="flex min-w-0 flex-col gap-3 p-3">
          <div class="flex items-center justify-between gap-3">
            <span
              v-if="!isEmpty"
              class="flex min-w-0 items-center gap-1.5 text-xs text-n-slate-11"
            >
              <span
                class="size-1.5 shrink-0 rounded-full"
                :class="STATUS_DOT_CLASSES[preview.status]"
              />
              {{ statusLabel }}
            </span>
          </div>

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
                :class="change.isBlocked ? 'text-n-ruby-11' : 'text-n-amber-11'"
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
</template>
