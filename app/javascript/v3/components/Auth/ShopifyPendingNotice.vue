<script setup>
import { onMounted, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import { readPendingShopifyInstallation } from 'dashboard/composables/useShopifyInstallation';
import AuthFeedback from './AuthFeedback.vue';

const { t } = useI18n();
const pending = ref(false);

// Shown on the sign-in screens only while a store connection waits for the person.
onMounted(() => {
  pending.value = readPendingShopifyInstallation().pending;
});
</script>

<template>
  <AuthFeedback v-if="pending" class="mb-4" data-testid="shopify-pending">
    {{ t('LOGIN.SHOPIFY_PENDING') }}
  </AuthFeedback>
</template>
