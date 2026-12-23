<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import { useContactName } from 'dashboard/composables/useContactName';
import { getContactNameDecoration } from 'shared/helpers/contactName';

const props = defineProps({
  contact: { type: Object, required: true },
  phoneVisible: { type: Boolean, default: true },
  emailVisible: { type: Boolean, default: true },
});

const { contactDisplayName } = useContactName();
const { t } = useI18n();
const name = computed(() =>
  contactDisplayName(props.contact, {
    phoneVisible: props.phoneVisible,
    emailVisible: props.emailVisible,
  })
);
const decoration = computed(() => getContactNameDecoration(props.contact.name));
</script>

<template>
  <span class="inline-flex max-w-full min-w-0 items-baseline">
    <bdi dir="auto" class="min-w-0 truncate">{{ name }}</bdi>
    <span
      v-if="decoration"
      class="ms-1 shrink-0 text-[0.6875rem] font-normal text-n-slate-11"
    >
      {{ t('CONTACTS_LAYOUT.DETAILS.DATE_SEPARATOR') }} {{ decoration }}
    </span>
  </span>
</template>
