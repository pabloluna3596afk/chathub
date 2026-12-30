<script setup>
import { computed, ref, watch } from 'vue';
import { useRoute } from 'vue-router';
import { useI18n } from 'vue-i18n';
import { useMapGetter } from 'dashboard/composables/store.js';

import HelpCenterLayout from 'dashboard/components-next/HelpCenter/HelpCenterLayout.vue';
import VerticalTabs from 'dashboard/components-next/vertical-tabs/VerticalTabs.vue';
import PortalGeneralSettings from './PortalGeneralSettings.vue';
import PortalConfigurationSettings from './PortalConfigurationSettings.vue';
import PortalLayoutContentSettings from './PortalLayoutContentSettings.vue';
import PortalIntegrationsSettings from './PortalIntegrationsSettings.vue';
import PortalAccessSettings from './PortalAccessSettings.vue';
import { useAdmin } from 'dashboard/composables/useAdmin';
import Spinner from 'dashboard/components-next/spinner/Spinner.vue';
import SaveBar from 'dashboard/components-next/SaveBar.vue';
import { providePageSave } from 'dashboard/composables/usePageSave';

const props = defineProps({
  portals: {
    type: Array,
    required: true,
  },
  isFetching: {
    type: Boolean,
    required: true,
  },
});

const emit = defineEmits([
  'updatePortal',
  'updatePortalConfiguration',
  'deletePortal',
  'refreshStatus',
  'sendCnameInstructions',
]);

const { t } = useI18n();
const route = useRoute();
const { isAdmin } = useAdmin();
const pageSave = providePageSave();

const activeTab = ref('general');

const settingsTabs = computed(() => [
  {
    id: 'general',
    label: t('HELP_CENTER.PORTAL_SETTINGS.NAV.GENERAL'),
    icon: 'i-lucide-settings-2',
  },
  {
    id: 'domain',
    label: t('HELP_CENTER.PORTAL_SETTINGS.NAV.DOMAIN'),
    icon: 'i-lucide-globe',
  },
  {
    id: 'appearance',
    label: t('HELP_CENTER.PORTAL_SETTINGS.NAV.APPEARANCE'),
    icon: 'i-lucide-palette',
  },
  {
    id: 'integrations',
    label: t('HELP_CENTER.PORTAL_SETTINGS.NAV.INTEGRATIONS'),
    icon: 'i-lucide-blocks',
  },
  ...(isAdmin.value
    ? [
        {
          id: 'access',
          label: t('HELP_CENTER.PORTAL_SETTINGS.NAV.ACCESS'),
          icon: 'i-lucide-lock',
        },
      ]
    : []),
]);

const currentPortalSlug = computed(() => route.params.portalSlug);
const selectedPortalId = ref(null);
watch(
  [currentPortalSlug, () => props.portals],
  ([slug, portals]) => {
    const portal = portals.find(item => item.slug === slug);
    if (portal) selectedPortalId.value = portal.id;
  },
  { immediate: true }
);

const isSwitchingPortal = useMapGetter('portals/isSwitchingPortal');
const isFetchingSSLStatus = useMapGetter('portals/isFetchingSSLStatus');

const activePortal = computed(() => {
  return props.portals?.find(portal => portal.id === selectedPortalId.value);
});
const allowNavigation = to =>
  to.name === 'portals_settings_index' &&
  (to.params.portalSlug === currentPortalSlug.value ||
    (pageSave.saving.value &&
      props.portals.some(
        portal =>
          portal.slug === to.params.portalSlug &&
          portal.id === selectedPortalId.value
      )));

const isLoading = computed(() => props.isFetching || isSwitchingPortal.value);

const handleUpdatePortal = portal => {
  emit('updatePortal', portal);
};

const handleUpdatePortalConfiguration = portal => {
  emit('updatePortalConfiguration', portal);
};

const fetchSSLStatus = () => {
  emit('refreshStatus');
};

const handleSendCnameInstructions = payload => {
  emit('sendCnameInstructions', payload);
};

const handleDeletePortal = portal => {
  emit('deletePortal', portal);
};
</script>

<template>
  <HelpCenterLayout
    scroll-header
    :show-pagination-footer="false"
    :breadcrumb-label="t('HELP_CENTER.BREADCRUMB.SETTINGS')"
  >
    <template #content>
      <div
        v-if="isLoading"
        class="flex items-center justify-center py-10 pt-2 pb-8 text-n-slate-11"
      >
        <Spinner />
      </div>
      <VerticalTabs
        v-if="activePortal"
        :key="activePortal.id"
        v-model="activeTab"
        :inert="isLoading"
        :tabs="settingsTabs"
        content-class="max-w-[40rem] pb-8"
      >
        <template #general>
          <PortalGeneralSettings
            :active-portal="activePortal"
            :is-fetching="isFetching"
            @update-portal="handleUpdatePortal"
            @delete-portal="handleDeletePortal"
          />
        </template>

        <template #domain>
          <PortalConfigurationSettings
            :active-portal="activePortal"
            :is-fetching="isFetching"
            :is-fetching-status="isFetchingSSLStatus"
            @update-portal-configuration="handleUpdatePortalConfiguration"
            @refresh-status="fetchSSLStatus"
            @send-cname-instructions="handleSendCnameInstructions"
          />
        </template>

        <template #appearance>
          <PortalLayoutContentSettings
            :active-portal="activePortal"
            :is-fetching="isFetching"
            @update-portal-configuration="handleUpdatePortalConfiguration"
          />
        </template>

        <template v-if="isAdmin" #access>
          <PortalAccessSettings
            :active-portal="activePortal"
            :is-fetching="isFetching"
            @update-portal-configuration="handleUpdatePortalConfiguration"
          />
        </template>
        <template #integrations>
          <PortalIntegrationsSettings
            :active-portal="activePortal"
            :is-fetching="isFetching"
            @update-portal-configuration="handleUpdatePortalConfiguration"
          />
        </template>
      </VerticalTabs>
      <SaveBar
        :has-changes="pageSave.hasChanges.value"
        :saving="pageSave.saving.value"
        :failed-sections="pageSave.error.value"
        :allow-navigation="allowNavigation"
        @save="pageSave.save"
        @discard="pageSave.discard"
      />
    </template>
  </HelpCenterLayout>
</template>
