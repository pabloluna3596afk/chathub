<script>
import { provide, ref } from 'vue';
import { downloadFile } from '@chatwoot/utils';
import { downloadAttachment } from 'dashboard/components-next/message/media/attachment';
import {
  CHAT_ACTION_MENU_CLASS,
  CHAT_ACTION_MENU_SEPARATOR_CLASS,
} from 'dashboard/helper/chatActionMenu';
import { useAlert } from 'dashboard/composables';
import { mapGetters } from 'vuex';
import { useMessageFormatter } from 'shared/composables/useMessageFormatter';
import ContextMenu from 'dashboard/components/ui/ContextMenu.vue';
import AddCannedModal from 'dashboard/routes/dashboard/settings/canned/AddCanned.vue';
import { useSnakeCase } from 'dashboard/composables/useTransformKeys';
import { copyTextToClipboard } from 'shared/helpers/clipboard';
import { parseAPIErrorResponse } from 'dashboard/store/utils/api';
import { conversationUrl, frontendURL } from '../../../helper/URLHelper';
import { LOCAL_STORAGE_KEYS } from 'dashboard/constants/localStorage';
import { LocalStorage } from 'shared/helpers/localStorage';
import { emitter } from 'shared/helpers/mitt';
import { BUS_EVENTS } from 'shared/constants/busEvents';
import {
  ACCOUNT_EVENTS,
  CONVERSATION_EVENTS,
} from '../../../helper/AnalyticsHelper/events';
import { useTrack } from 'dashboard/composables';
import NextButton from 'dashboard/components-next/button/Button.vue';
import MenuItem from 'dashboard/components/widgets/conversation/contextMenu/menuItem.vue';
import ReportCaptainMessageDialog from './ReportCaptainMessageDialog.vue';
import TeleportWithDirection from 'dashboard/components-next/TeleportWithDirection.vue';

export default {
  components: {
    AddCannedModal,
    ContextMenu,
    NextButton,
    MenuItem,
    ReportCaptainMessageDialog,
    TeleportWithDirection,
  },
  props: {
    menuId: { type: String, default: undefined },
    message: {
      type: Object,
      required: true,
    },
    isOpen: {
      type: Boolean,
      default: false,
    },
    enabledOptions: {
      type: Object,
      default: () => ({}),
    },
    contextMenuPosition: {
      type: Object,
      default: () => ({}),
    },
    hideButton: {
      type: Boolean,
      default: false,
    },
  },
  emits: ['open', 'close', 'replyTo'],
  setup() {
    const { getPlainText } = useMessageFormatter();
    provide('polishedConversationMenu', ref(true));

    return {
      getPlainText,
      CHAT_ACTION_MENU_CLASS,
      CHAT_ACTION_MENU_SEPARATOR_CLASS,
    };
  },
  data() {
    return {
      isCannedResponseModalOpen: false,
      showDeleteModal: false,
    };
  },
  computed: {
    menuSections() {
      const actions = [
        ['replyTo', 'REPLY_TO', 'reply', 'handleReplyTo'],
        ['downloadAudio', 'DOWNLOAD', 'download', 'handleDownloadAudio'],
        ['copy', 'COPY', 'copy', 'handleCopy'],
        ['translate', 'TRANSLATE', 'languages', 'handleTranslate'],
        ['copyLink', 'COPY_PERMALINK', 'link', 'copyLinkToMessage'],
        ['privateNote', 'ADD_PRIVATE_NOTE', 'lock', 'handleAddPrivateNote'],
        ['createTask', 'CREATE_INTERNAL_TASK', 'clipboard', 'handleCreateTask'],
        [
          'cannedResponse',
          'CREATE_A_CANNED_RESPONSE',
          'message-square',
          'showCannedResponseModal',
        ],
        ['report', 'REPORT_MESSAGE.LABEL', 'flag', 'openReportDialog'],
        ['delete', 'DELETE', 'trash', 'openDeleteModal'],
      ];
      const items = actions
        .filter(([key]) => this.enabledOptions[key])
        .map(([key, label, icon, handler]) => ({
          label: this.$t(
            key === 'downloadAudio'
              ? 'CONVERSATION.DOWNLOAD'
              : `CONVERSATION.CONTEXT_MENU.${label}`
          ),
          icon: `i-lucide-${icon}`,
          action: key,
          value: handler,
        }));
      return [
        {
          items: items.filter(item =>
            [
              'replyTo',
              'downloadAudio',
              'copy',
              'translate',
              'copyLink',
            ].includes(item.action)
          ),
        },
        {
          items: items.filter(
            item =>
              ![
                'replyTo',
                'downloadAudio',
                'copy',
                'translate',
                'copyLink',
                'delete',
              ].includes(item.action)
          ),
        },
        { items: items.filter(item => item.action === 'delete') },
      ].filter(section => section.items.length);
    },
    ...mapGetters({
      getAccount: 'accounts/getAccount',
      currentAccountId: 'getCurrentAccountId',
      getUISettings: 'getUISettings',
    }),
    plainTextContent() {
      return this.getPlainText(this.messageContent);
    },
    conversationId() {
      return this.message.conversation_id ?? this.message.conversationId;
    },
    messageId() {
      return this.message.id;
    },
    messageContent() {
      return this.message.content;
    },
    contentAttributes() {
      return useSnakeCase(
        this.message.content_attributes ?? this.message.contentAttributes
      );
    },
  },
  methods: {
    handleMenuAction({ value }) {
      this[value]();
    },
    async copyLinkToMessage() {
      const fullConversationURL =
        window.chatwootConfig.hostURL +
        frontendURL(
          conversationUrl({
            id: this.conversationId,
            accountId: this.currentAccountId,
          })
        );
      await copyTextToClipboard(
        `${fullConversationURL}?messageId=${this.messageId}`
      );
      useAlert(this.$t('CONVERSATION.CONTEXT_MENU.LINK_COPIED'));
      this.handleClose();
    },
    async handleCopy() {
      await copyTextToClipboard(this.plainTextContent);
      useAlert(this.$t('CONTACT_PANEL.COPY_SUCCESSFUL'));
      this.handleClose();
    },
    showCannedResponseModal() {
      useTrack(ACCOUNT_EVENTS.ADDED_TO_CANNED_RESPONSE);
      this.isCannedResponseModalOpen = true;
    },
    hideCannedResponseModal() {
      this.isCannedResponseModalOpen = false;
      this.handleClose();
    },
    handleOpen(e) {
      this.$emit('open', e);
    },
    handleClose(e) {
      this.$emit('close', e);
    },
    async handleTranslate() {
      const { locale: accountLocale } = this.getAccount(this.currentAccountId);
      const agentLocale = this.getUISettings?.locale;
      const targetLanguage = agentLocale || accountLocale || 'en';
      try {
        await this.$store.dispatch('translateMessage', {
          conversationId: this.conversationId,
          messageId: this.messageId,
          targetLanguage,
        });
        useTrack(CONVERSATION_EVENTS.TRANSLATE_A_MESSAGE);
      } catch (error) {
        useAlert(parseAPIErrorResponse(error));
      }
      this.handleClose();
    },
    handleReplyTo() {
      this.$emit('replyTo', this.message);
      this.handleClose();
    },
    handleDownloadAudio() {
      this.handleClose();
      return downloadAttachment(this.message.audioAttachment, downloadFile);
    },
    handleAddPrivateNote() {
      const replyStorageKey = LOCAL_STORAGE_KEYS.MESSAGE_REPLY_TO;
      LocalStorage.updateJsonStore(
        replyStorageKey,
        this.conversationId,
        this.messageId
      );
      emitter.emit(BUS_EVENTS.START_PRIVATE_NOTE_ON_MESSAGE);
      this.handleClose();
    },
    handleCreateTask() {
      emitter.emit(BUS_EVENTS.CREATE_TASK_FROM_MESSAGE, this.message);
      this.handleClose();
    },
    openDeleteModal() {
      this.handleClose();
      this.showDeleteModal = true;
    },
    async confirmDeletion() {
      try {
        await this.$store.dispatch('deleteMessage', {
          conversationId: this.conversationId,
          messageId: this.messageId,
        });
        useAlert(this.$t('CONVERSATION.SUCCESS_DELETE_MESSAGE'));
        this.handleClose();
      } catch (error) {
        useAlert(this.$t('CONVERSATION.FAIL_DELETE_MESSSAGE'));
      }
    },
    closeDeleteModal() {
      this.showDeleteModal = false;
    },
    openReportDialog() {
      this.handleClose();
      this.$refs.reportDialog?.open();
    },
  },
};
</script>

<template>
  <div class="context-menu">
    <!-- Add To Canned Responses -->
    <TeleportWithDirection
      v-if="isCannedResponseModalOpen && enabledOptions['cannedResponse']"
      to="body"
    >
      <AddCannedModal
        :response-content="plainTextContent"
        :on-close="hideCannedResponseModal"
      />
    </TeleportWithDirection>
    <!-- Confirm Deletion -->
    <woot-delete-modal
      v-if="showDeleteModal && enabledOptions['delete']"
      v-model:show="showDeleteModal"
      class="context-menu--delete-modal"
      :on-close="closeDeleteModal"
      :on-confirm="confirmDeletion"
      :title="$t('CONVERSATION.CONTEXT_MENU.DELETE_CONFIRMATION.TITLE')"
      :message="$t('CONVERSATION.CONTEXT_MENU.DELETE_CONFIRMATION.MESSAGE')"
      :confirm-text="$t('CONVERSATION.CONTEXT_MENU.DELETE_CONFIRMATION.DELETE')"
      :reject-text="$t('CONVERSATION.CONTEXT_MENU.DELETE_CONFIRMATION.CANCEL')"
    />
    <NextButton
      v-if="!hideButton"
      ghost
      slate
      sm
      icon="i-lucide-ellipsis-vertical"
      class="invisible group-hover/context-menu:visible"
      @click="handleOpen"
    />
    <ContextMenu
      v-if="isOpen && !isCannedResponseModalOpen"
      :x="contextMenuPosition.x"
      :y="contextMenuPosition.y"
      @close="handleClose"
    >
      <div
        :id="menuId"
        v-overlay-scrollbar
        role="menu"
        class="max-h-[calc(100dvh-2rem)] overflow-y-auto"
        :class="CHAT_ACTION_MENU_CLASS"
      >
        <slot name="before" />
        <template v-for="(section, index) in menuSections" :key="index">
          <hr v-if="index" :class="CHAT_ACTION_MENU_SEPARATOR_CLASS" />
          <MenuItem
            v-for="item in section.items"
            :key="item.action"
            :option="item"
            :variant="item.action === 'delete' ? 'destructive' : 'icon'"
            role="menuitem"
            @click.stop="handleMenuAction(item)"
          />
        </template>
      </div>
    </ContextMenu>
    <ReportCaptainMessageDialog
      v-if="enabledOptions['report']"
      ref="reportDialog"
      :message-id="messageId"
    />
  </div>
</template>

<style lang="scss" scoped>
.context-menu--delete-modal {
  :deep(.modal-container) {
    @apply max-w-[30rem];

    h2 {
      @apply font-medium text-base;
    }
  }
}
</style>
