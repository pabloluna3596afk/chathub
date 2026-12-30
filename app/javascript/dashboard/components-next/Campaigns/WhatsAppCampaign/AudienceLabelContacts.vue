<script setup>
import { computed, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import { useDebounceFn } from '@vueuse/core';

import { useAbortableRequest } from 'dashboard/composables/useAbortableRequest';
import ContactAPI from 'dashboard/api/contacts';

import Avatar from 'dashboard/components-next/avatar/Avatar.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';
import SearchInput from 'dashboard/components-next/input/SearchInput.vue';
import CompactTable from 'dashboard/components-next/compact-table/CompactTable.vue';
import OverlayScrollArea from 'dashboard/components-next/OverlayScrollArea.vue';
import Popover from 'dashboard/components-next/popover/Popover.vue';
import PaginationFooter from 'dashboard/components-next/pagination/PaginationFooter.vue';

const props = defineProps({
  contactPreview: { type: Object, default: null },
  label: {
    type: Object,
    required: true,
  },
});

const CONTACTS_PER_PAGE = 15;
const PREVIEW_COUNT = 6;

const { t } = useI18n();
const contactTitle = computed(() =>
  props.contactPreview
    ? `${t('CAMPAIGN.WHATSAPP.FORM.AUDIENCE.CONTACTS.TITLE')}: ${props.label.title}`
    : `${t('CAMPAIGN.WHATSAPP.FORM.AUDIENCE.CONTACTS.TITLE')} ${t('CAMPAIGN.WHATSAPP.FORM.AUDIENCE.CONTACTS.TAGGED_WITH')} ${props.label.title}`
);
const columns = computed(() => [
  {
    key: 'name',
    label: t('CONTACTS_LAYOUT.TABLE.COLUMNS.NAME'),
    class: 'w-1/2',
  },
  {
    key: 'phone_number',
    label: t('CONTACTS_LAYOUT.TABLE.COLUMNS.PHONE'),
    value: contact => contact.phone_number || contact.email,
    class: 'w-1/2',
    numeric: true,
  },
]);

const popoverRef = ref(null);
const dialogRef = ref(null);
const contacts = ref([]);
const totalCount = ref(0);
const currentPage = ref(1);
const searchQuery = ref('');

const { run: runContactsRequest, isPending: isFetching } =
  useAbortableRequest();

const previewContacts = computed(() => contacts.value.slice(0, PREVIEW_COUNT));

const searchPayload = computed(() => ({
  payload: [
    {
      attribute_key: 'labels',
      filter_operator: 'equal_to',
      values: [props.label.title],
    },
  ],
}));

const fetchContacts = async () => {
  try {
    const response = await runContactsRequest(signal =>
      searchQuery.value
        ? ContactAPI.filter(
            currentPage.value,
            'name',
            searchPayload.value,
            undefined,
            searchQuery.value,
            {
              signal,
            }
          )
        : ContactAPI.get(
            currentPage.value,
            'name',
            props.label.title,
            undefined,
            {
              signal,
            }
          )
    );
    if (!response) return;
    contacts.value = response.data.payload;
    totalCount.value = response.data.meta.count;
  } catch {
    contacts.value = [];
    totalCount.value = 0;
  }
};

const handleOpen = () => {
  searchQuery.value = '';
  currentPage.value = 1;
  if (props.contactPreview) {
    contacts.value = props.contactPreview.payload;
    totalCount.value = props.contactPreview.meta.count;
  } else fetchContacts();
};

const handleExpand = () => {
  popoverRef.value.hide();
  dialogRef.value.open();
};

const handlePageChange = page => {
  currentPage.value = page;
  fetchContacts();
};

const handleSearch = useDebounceFn(() => {
  currentPage.value = 1;
  fetchContacts();
}, 300);
</script>

<template>
  <Popover
    ref="popoverRef"
    :align="contactPreview ? 'start' : 'end'"
    @show="handleOpen"
  >
    <Button
      intent="link"
      size="sm"
      :label="t('CAMPAIGN.WHATSAPP.FORM.AUDIENCE.VIEW')"
    />
    <template #content>
      <div class="flex w-[26rem] max-w-[calc(100vw-2rem)] flex-col gap-3 p-3.5">
        <div class="flex min-w-0 items-start justify-between gap-2">
          <h3 class="min-w-0 break-words text-ctl font-medium text-n-slate-12">
            {{ contactTitle }}
          </h3>
          <Button
            v-if="!contactPreview"
            v-tooltip="t('CAMPAIGN.WHATSAPP.FORM.AUDIENCE.CONTACTS.EXPAND')"
            intent="tertiary"
            size="sm"
            icon="i-lucide-maximize-2"
            :aria-label="t('CAMPAIGN.WHATSAPP.FORM.AUDIENCE.CONTACTS.EXPAND')"
            @click="handleExpand"
          />
          <Button
            intent="tertiary"
            size="sm"
            icon="i-lucide-x"
            :aria-label="t('GENERAL.CLOSE')"
            @click="popoverRef.hide()"
          />
        </div>
        <CompactTable
          :columns="columns"
          :rows="previewContacts"
          :mobile-cards="false"
          :label="contactTitle"
          :is-loading="isFetching"
          :loading-rows="6"
          :empty-message="
            t('CAMPAIGN.WHATSAPP.FORM.AUDIENCE.CONTACTS.EMPTY_STATE')
          "
        >
          <template #leading="{ row }">
            <Avatar
              :name="row.name"
              :src="row.thumbnail"
              :size="24"
              rounded-full
            />
          </template>
        </CompactTable>
        <p
          v-if="contactPreview && totalCount > previewContacts.length"
          class="mb-0 text-xs text-n-slate-11"
        >
          {{
            t('CAMPAIGN.WHATSAPP.FORM.AUDIENCE.PREVIEW_LIMIT', {
              count: previewContacts.length,
              total: totalCount,
            })
          }}
        </p>
      </div>
    </template>
  </Popover>
  <Dialog
    ref="dialogRef"
    width="contacts"
    compact
    :aria-label="contactTitle"
    :show-cancel-button="false"
    :show-confirm-button="false"
  >
    <div class="flex min-w-0 flex-col gap-3.5">
      <div class="flex min-w-0 items-start justify-between gap-3">
        <h3 class="min-w-0 break-words text-sm font-medium text-n-slate-12">
          {{ contactTitle }}
        </h3>
        <Button
          intent="tertiary"
          size="sm"
          icon="i-lucide-x"
          :aria-label="t('GENERAL.CLOSE')"
          @click="dialogRef.close()"
        />
      </div>
      <SearchInput
        v-model="searchQuery"
        tall
        :placeholder="
          t('CAMPAIGN.WHATSAPP.FORM.AUDIENCE.CONTACTS.SEARCH_PLACEHOLDER')
        "
        @input="handleSearch"
      />
      <OverlayScrollArea class="max-h-[min(35.75rem,calc(90dvh-14rem))]">
        <CompactTable
          :columns="columns"
          :rows="contacts"
          :mobile-cards="false"
          :label="contactTitle"
          :is-loading="isFetching"
          :loading-rows="15"
          :empty-message="
            t('CAMPAIGN.WHATSAPP.FORM.AUDIENCE.CONTACTS.EMPTY_STATE')
          "
        >
          <template #leading="{ row }">
            <Avatar
              :name="row.name"
              :src="row.thumbnail"
              :size="24"
              rounded-full
            />
          </template>
        </CompactTable>
      </OverlayScrollArea>
    </div>
    <template #footer>
      <PaginationFooter
        :current-page="currentPage"
        :total-items="totalCount"
        :items-per-page="CONTACTS_PER_PAGE"
        full-count
        hide-edge-navigation-on-mobile
        class="!h-auto !min-h-0 !gap-2 !border-0 !bg-transparent !p-0 before:hidden [&>div>span]:!whitespace-normal [&>div>span]:!line-clamp-none"
        @update:current-page="handlePageChange"
      />
    </template>
  </Dialog>
</template>
