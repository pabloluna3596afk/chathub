<script>
import PageHeader from '../../SettingsSubPageHeader.vue';
import BandwidthSms from './BandwidthSms.vue';
import Twilio from './Twilio.vue';
import TabBar from 'dashboard/components-next/tabbar/TabBar.vue';

export default {
  components: {
    PageHeader,
    TabBar,
    Twilio,
    BandwidthSms,
  },
  data() {
    return {
      provider: 'twilio',
    };
  },
  computed: {
    providers() {
      return [
        {
          key: 'twilio',
          label: this.$t('INBOX_MGMT.ADD.SMS.PROVIDERS.TWILIO'),
        },
        {
          key: '360dialog',
          label: this.$t('INBOX_MGMT.ADD.SMS.PROVIDERS.BANDWIDTH'),
        },
      ];
    },
  },
};
</script>

<template>
  <div class="h-full w-full p-6 col-span-6">
    <PageHeader
      :header-title="$t('INBOX_MGMT.ADD.SMS.TITLE')"
      :header-content="$t('INBOX_MGMT.ADD.SMS.DESC')"
    />
    <TabBar
      class="mb-4"
      :tabs="providers"
      :tab-list-label="$t('INBOX_MGMT.ADD.SMS.PROVIDERS.LABEL')"
      :initial-active-tab="providers.findIndex(({ key }) => key === provider)"
      @tab-changed="provider = $event.key"
    />
    <Twilio v-if="provider === 'twilio'" type="sms" />
    <BandwidthSms v-else />
  </div>
</template>
