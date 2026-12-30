<script setup>
import { useRouter } from 'vue-router';
import { computed, onActivated, onMounted, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import { useAlert } from 'dashboard/composables';
import Avatar from 'next/avatar/Avatar.vue';
import { useAdmin } from 'dashboard/composables/useAdmin';
import SettingsLayout from '../SettingsLayout.vue';
import BaseSettingsHeader from '../components/BaseSettingsHeader.vue';
import SettingsHeaderAction from '../components/SettingsHeaderAction.vue';
import {
  useMapGetter,
  useStoreGetters,
  useStore,
} from 'dashboard/composables/store';
import ChannelName from './components/ChannelName.vue';
import ChannelIcon from 'next/icon/ChannelIcon.vue';
import CompactTable from 'dashboard/components-next/compact-table/CompactTable.vue';
import ListTable from 'dashboard/components-next/compact-table/ListTable.vue';
import {
  getInboxIdentifier,
  getInboxChannelName,
  searchInboxes,
} from 'dashboard/helper/inbox';

const getters = useStoreGetters();
const router = useRouter();
const store = useStore();
const { t } = useI18n();
const { isAdmin } = useAdmin();

const showDeletePopup = ref(false);
const selectedInbox = ref({});

const inboxes = useMapGetter('inboxes/getInboxes');

onActivated(() => {
  store.dispatch('inboxes/get');
});

const inboxesList = computed(() => {
  return inboxes.value
    ?.map(inbox => ({
      ...inbox,
      channel_identifier: getInboxIdentifier(inbox),
    }))
    .sort((a, b) => a.name.localeCompare(b.name));
});

const searchRecords = searchInboxes;

const uiFlags = computed(() => getters['inboxes/getUIFlags'].value);

const deleteConfirmText = computed(
  () => `${t('INBOX_MGMT.DELETE.CONFIRM.YES')} ${selectedInbox.value.name}`
);

const deleteRejectText = computed(
  () => `${t('INBOX_MGMT.DELETE.CONFIRM.NO')} ${selectedInbox.value.name}`
);

const confirmDeleteMessage = computed(
  () => `${t('INBOX_MGMT.DELETE.CONFIRM.MESSAGE')} ${selectedInbox.value.name}?`
);
const confirmPlaceHolderText = computed(
  () =>
    `${t('INBOX_MGMT.DELETE.CONFIRM.PLACE_HOLDER', {
      inboxName: selectedInbox.value.name,
    })}`
);

const deleteInbox = async ({ id }) => {
  try {
    await store.dispatch('inboxes/delete', id);
    useAlert(t('INBOX_MGMT.DELETE.API.SUCCESS_MESSAGE'));
  } catch (error) {
    useAlert(t('INBOX_MGMT.DELETE.API.ERROR_MESSAGE'));
  }
};
const closeDelete = () => {
  showDeletePopup.value = false;
  selectedInbox.value = {};
};

const confirmDeletion = () => {
  deleteInbox(selectedInbox.value);
  closeDelete();
};
const openDelete = inbox => {
  showDeletePopup.value = true;
  selectedInbox.value = inbox;
};

const channelName = row =>
  getInboxChannelName(row, t, getters['globalConfig/get'].value.apiChannelName);
const columns = computed(() => [
  {
    priority: 'essential',
    minWidth: 14,
    maxWidth: 24,
    name: true,
    key: 'name',
    sortKey: 'name',
    label: t('INBOX_MGMT.LIST.NAME'),
  },
  {
    priority: 'essential',
    minWidth: 10,
    maxWidth: 16,
    subtitle: true,
    key: 'channel',
    sortKey: 'channel',
    value: channelName,
    cardValueVisible: row => Boolean(row.channel_identifier),
    filter: {
      value: channelName,
      options: [...new Set(inboxesList.value.map(channelName))].map(value => ({
        value,
        label: value,
      })),
    },
    label: t('INBOX_MGMT.LIST.CHANNEL'),
  },
  {
    priority: 'useful',
    minWidth: 12,
    maxWidth: 22,
    name: true,
    subtitle: true,
    key: 'channel_identifier',
    sortKey: 'channel_identifier',
    label: t('INBOX_MGMT.LIST.IDENTIFIER'),
  },
]);

const openSettings = inbox =>
  router.push({ name: 'settings_inbox_show', params: { inboxId: inbox.id } });

const getInboxActions = () =>
  isAdmin.value
    ? [
        {
          action: 'settings',
          label: t('INBOX_MGMT.SETTINGS'),
          icon: 'i-lucide-settings',
        },
        {
          action: 'delete',
          label: t('INBOX_MGMT.DELETE.BUTTON_TEXT'),
          icon: 'i-lucide-trash-2',
        },
      ]
    : [];

const handleInboxAction = ({ row, action }) => {
  if (action === 'settings') openSettings(row);
  if (action === 'delete') openDelete(row);
};

onMounted(() => {
  store.dispatch('inboxes/get');
});
</script>

<template>
  <SettingsLayout
    :no-records-found="!inboxesList.length"
    :no-records-message="$t('INBOX_MGMT.LIST.404')"
    :is-loading="uiFlags.isFetching && !inboxesList.length"
  >
    <template #header>
      <BaseSettingsHeader
        :title="$t('INBOX_MGMT.HEADER')"
        :description="$t('INBOX_MGMT.DESCRIPTION')"
        :link-text="$t('INBOX_MGMT.LEARN_MORE')"
        feature-name="inboxes"
      >
        <template #actions>
          <router-link v-if="isAdmin" :to="{ name: 'settings_inbox_new' }">
            <SettingsHeaderAction :label="$t('SETTINGS.INBOXES.NEW_INBOX')" />
          </router-link>
        </template>
      </BaseSettingsHeader>
    </template>
    <template #loading>
      <CompactTable
        is-loading
        :label="$t('INBOX_MGMT.HEADER')"
        :columns="columns"
        :row-actions="getInboxActions"
      />
    </template>
    <template #body>
      <ListTable
        :search="searchRecords"
        :search-placeholder="$t('INBOX_MGMT.SEARCH_PLACEHOLDER')"
        :count-label="count => t('INBOX_MGMT.COUNT', { n: count })"
        :label="$t('INBOX_MGMT.HEADER')"
        :columns="columns"
        :rows="inboxesList"
        :clickable="isAdmin"
        :row-actions="getInboxActions"
        @row-click="openSettings"
        @action="handleInboxAction"
      >
        <template #leading="{ row: inbox, size }">
          <Avatar
            v-if="inbox.avatar_url"
            :src="inbox.avatar_url"
            :name="inbox.name"
            :size="size"
          />
          <span
            v-else
            class="grid place-items-center rounded-lg bg-n-alpha-2"
            :class="size > 24 ? 'size-8' : 'size-6'"
          >
            <ChannelIcon
              class="size-3.5"
              variant="colored-line"
              :inbox="inbox"
            />
          </span>
        </template>
        <template #cell-channel="{ row: inbox }">
          <ChannelName
            class="block truncate"
            :channel-type="inbox.channel_type"
            :medium="inbox.medium"
            :voice-enabled="inbox.voice_enabled"
          />
        </template>
        <template #meta="{ row: inbox }">
          <bdi v-if="inbox.channel_identifier" dir="auto">{{
            inbox.channel_identifier
          }}</bdi>
          <ChannelName
            v-else
            :channel-type="inbox.channel_type"
            :medium="inbox.medium"
            :voice-enabled="inbox.voice_enabled"
          />
        </template>
      </ListTable>
    </template>

    <woot-confirm-delete-modal
      v-if="showDeletePopup"
      v-model:show="showDeletePopup"
      :title="$t('INBOX_MGMT.DELETE.CONFIRM.TITLE')"
      :message="confirmDeleteMessage"
      :confirm-text="deleteConfirmText"
      :reject-text="deleteRejectText"
      :confirm-value="selectedInbox.name"
      :confirm-place-holder-text="confirmPlaceHolderText"
      @on-confirm="confirmDeletion"
      @on-close="closeDelete"
    />
  </SettingsLayout>
</template>
