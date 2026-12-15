<script setup>
import { computed, ref, watch } from 'vue';
import { useRouter } from 'vue-router';
import { useAccount } from 'dashboard/composables/useAccount';
import { useAdmin } from 'dashboard/composables/useAdmin';
import { useStore } from 'dashboard/composables/store';
import Breadcrumb from 'dashboard/components-next/breadcrumb/Breadcrumb.vue';
import SettingsLayout from '../../SettingsLayout.vue';
import ContactOwnerSettings from '../components/ContactOwnerSettings.vue';

const { accountId, currentAccount, accountScopedRoute, route } = useAccount();
const { isAdmin } = useAdmin();
const store = useStore();
const router = useRouter();
const loading = ref(true);
const eligible = computed(
  () => isAdmin.value && currentAccount.value?.contact_owner_available === true
);

watch(
  accountId,
  async (id, previous, onCleanup) => {
    loading.value = true;
    let active = true;
    onCleanup(() => {
      active = false;
    });
    const account = await store.dispatch('accounts/get', { accountId: id });
    if (!active) return;
    if (!account) {
      if (route.name === 'contact_owner_settings') {
        router.replace(accountScopedRoute('home'));
      }
      return;
    }
    loading.value = false;
  },
  { immediate: true }
);

watch([eligible, loading], ([allowed, pending]) => {
  if (route.name === 'contact_owner_settings' && !pending && !allowed) {
    router.replace(accountScopedRoute('home'));
  }
});
</script>

<template>
  <SettingsLayout :is-loading="loading">
    <template #header>
      <Breadcrumb
        :items="[
          {
            label: $t('ASSIGNMENT_POLICY.INDEX.HEADER.TITLE'),
            routeName: 'assignment_policy_index',
          },
          { label: $t('CONTACT_OWNER.TITLE') },
        ]"
        @click="item => router.push(accountScopedRoute(item.routeName))"
      />
    </template>
    <template #body>
      <ContactOwnerSettings v-if="!loading && eligible" :key="accountId" />
    </template>
  </SettingsLayout>
</template>
