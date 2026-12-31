<script setup>
import { computed, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import { dynamicTime } from 'shared/helpers/timeHelper';
import { getContactNameDecoration } from 'shared/helpers/contactName';

import { useContactName } from 'dashboard/composables/useContactName';
import Avatar from 'dashboard/components-next/avatar/Avatar.vue';
import ContactLabels from 'dashboard/components-next/Contacts/ContactLabels/ContactLabels.vue';

const props = defineProps({
  selectedContact: {
    type: Object,
    required: true,
  },
});

const emit = defineEmits(['upload', 'deleteAvatar']);

const { t, locale } = useI18n();
const { contactDisplayName } = useContactName();
const nameDecoration = computed(() =>
  getContactNameDecoration(props.selectedContact.name)
);

const avatarUrl = ref('');

const avatarSrc = computed(() => {
  return avatarUrl.value || props.selectedContact?.thumbnail || '';
});

const lastActivityAt = computed(() => {
  return props.selectedContact?.lastActivityAt
    ? dynamicTime(props.selectedContact.lastActivityAt, locale.value)
    : '';
});

const handleAvatarUpload = payload => {
  avatarUrl.value = payload.url;
  emit('upload', payload);
};

const handleAvatarDelete = () => {
  avatarUrl.value = '';
  emit('deleteAvatar');
};
</script>

<template>
  <div class="flex min-w-0 flex-col gap-3">
    <div class="flex min-w-0 items-start gap-3">
      <Avatar
        :src="avatarSrc"
        rounded-full
        :name="selectedContact.name || ''"
        :size="56"
        allow-upload
        hide-offline-status
        class="shrink-0"
        @upload="handleAvatarUpload"
        @delete="handleAvatarDelete"
      />
      <div class="min-w-0 flex-1">
        <h3
          class="break-words text-lg font-medium text-n-slate-12 [overflow-wrap:anywhere]"
          :title="selectedContact.name"
        >
          <bdi dir="auto">{{ contactDisplayName(selectedContact) }}</bdi>
          <span
            v-if="nameDecoration"
            class="ms-1 text-xs font-normal text-n-slate-11"
          >
            {{ t('CONTACTS_LAYOUT.DETAILS.DATE_SEPARATOR') }}
            {{ nameDecoration }}
          </span>
        </h3>
        <p v-if="lastActivityAt" class="mt-1 text-xs text-n-slate-11">
          {{
            t('CONTACTS_LAYOUT.DETAILS.LAST_ACTIVITY', { date: lastActivityAt })
          }}
        </p>
      </div>
    </div>
    <div class="min-w-0">
      <p class="mb-1 text-xs text-n-slate-11">
        {{ t('CONTACTS_LAYOUT.DETAILS.CONTACT_LABELS') }}
      </p>
      <ContactLabels :contact-id="selectedContact.id" />
    </div>
  </div>
</template>
