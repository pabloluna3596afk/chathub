<script setup>
import { computed, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import { useMapGetter, useStore } from 'dashboard/composables/store';
import { useContactOwner } from 'dashboard/composables/useContactOwner';
import { useAlert } from 'dashboard/composables';
import Banner from 'dashboard/components-next/banner/Banner.vue';

const { t, locale } = useI18n();
const store = useStore();
const chat = useMapGetter('getSelectedChat');
const user = useMapGetter('getCurrentUser');
const { contactOwnerEnabled } = useContactOwner();
const taking = ref(false);
const reservation = computed(() =>
  contactOwnerEnabled.value ? chat.value?.contact_owner_reservation : null
);
const time = computed(() =>
  reservation.value
    ? new Date(reservation.value.expires_at).toLocaleTimeString(locale.value, {
        hour: '2-digit',
        minute: '2-digit',
      })
    : ''
);
const take = async () => {
  if (taking.value || !reservation.value) return;
  taking.value = true;
  const conversationId = chat.value.id;
  try {
    await store.dispatch('assignAgent', {
      conversationId,
      agentId: user.value.id,
      assigneeType: 'User',
    });
  } catch {
    useAlert(t('CONTACT_OWNER.TAKE_ERROR'));
  } finally {
    taking.value = false;
  }
};
</script>

<template>
  <Banner
    v-if="reservation"
    color="amber"
    class="flex-wrap"
    role="status"
    :action-label="t('CONTACT_OWNER.TAKE')"
    :is-loading="taking"
    @action="take"
  >
    {{ t('CONTACT_OWNER.WAITING', { hora: time }) }}
  </Banner>
</template>
