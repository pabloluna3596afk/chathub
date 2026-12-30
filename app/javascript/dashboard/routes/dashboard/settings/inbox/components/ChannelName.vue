<script setup>
import { useI18n } from 'vue-i18n';
import { useStoreGetters } from 'dashboard/composables/store';
import { computed } from 'vue';
import { getInboxChannelName } from 'dashboard/helper/inbox';

const props = defineProps({
  channelType: {
    type: String,
    required: true,
  },
  medium: {
    type: String,
    default: '',
  },
  voiceEnabled: {
    type: Boolean,
    default: false,
  },
});
const getters = useStoreGetters();
const { t } = useI18n();
const globalConfig = computed(() => getters['globalConfig/get'].value);

const readableChannelName = computed(() =>
  getInboxChannelName(
    {
      channel_type: props.channelType,
      medium: props.medium,
      voice_enabled: props.voiceEnabled,
    },
    t,
    globalConfig.value.apiChannelName
  )
);
</script>

<template>
  <span>
    {{ readableChannelName }}
  </span>
</template>
