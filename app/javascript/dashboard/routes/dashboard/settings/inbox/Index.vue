<script setup>
import { useRouter } from 'vue-router';
import { computed, onActivated, onMounted, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import { useAlert } from 'dashboard/composables';
import Avatar from 'next/avatar/Avatar.vue';
import { useAdmin } from 'dashboard/composables/useAdmin';
import SettingsLayout from '../SettingsLayout.vue';
import BaseSettingsHeader from '../components/BaseSettingsHeader.vue';
import {
  useMapGetter,
  useStoreGetters,
  useStore,
} from 'dashboard/composables/store';
import ChannelName from './components/ChannelName.vue';
import ChannelIcon from 'next/icon/ChannelIcon.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import CompactTable from 'dashboard/components-next/compact-table/CompactTable.vue';
import { getInboxIdentifier, searchInboxes } from 'dashboard/helper/inbox';
import { useSessionListState } from 'dashboard/composables/useSessionListState';

const getters = useStoreGetters();
const router = useRouter();
const store = useStore();
const { t } = useI18n();
const { isAdmin } = useAdmin();

const showDeletePopup = ref(false);
const selectedInbox = ref({});
const searchQuery = useSessionListState('inboxes.search');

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

const filteredInboxesList = computed(() => {
  const query = searchQuery.value.trim();
  if (!query) return inboxesList.value;
  return searchInboxes(inboxesList.value, query);
});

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

const columns = computed(() => [
  { key: 'name', label: t('INBOX_MGMT.LIST.NAME'), class: 'w-2/5' },
  { key: 'channel', label: t('INBOX_MGMT.LIST.CHANNEL'), class: 'w-1/5' },
  { key: 'channel_identifier', label: t('INBOX_MGMT.LIST.IDENTIFIER') },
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
        v-model:search-query="searchQuery"
        :title="$t('INBOX_MGMT.HEADER')"
        :description="$t('INBOX_MGMT.DESCRIPTION')"
        :link-text="$t('INBOX_MGMT.LEARN_MORE')"
        :search-placeholder="$t('INBOX_MGMT.SEARCH_PLACEHOLDER')"
        feature-name="inboxes"
      >
        <template v-if="inboxesList?.length" #count>
          <span class="text-body-main text-n-slate-11">
            {{ $t('INBOX_MGMT.COUNT', { n: inboxesList.length }) }}
          </span>
        </template>
        <template #actions>
          <router-link v-if="isAdmin" :to="{ name: 'settings_inbox_new' }">
            <Button :label="$t('SETTINGS.INBOXES.NEW_INBOX')" size="sm" />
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
      <span
        v-if="!filteredInboxesList.length && searchQuery"
        class="flex-1 flex items-center justify-center py-20 text-center text-body-main !text-base text-n-slate-11"
      >
        {{ $t('INBOX_MGMT.NO_RESULTS') }}
      </span>
      <CompactTable
        v-else
        :label="$t('INBOX_MGMT.HEADER')"
        :columns="columns"
        :rows="filteredInboxesList"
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
      </CompactTable>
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
