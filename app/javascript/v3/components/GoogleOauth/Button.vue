<script setup>
import { ref, onMounted } from 'vue';
import Button from 'dashboard/components-next/button/Button.vue';

defineProps({
  ssoAccountId: { type: String, default: '' },
  ssoConversationId: { type: String, default: '' },
  redirectUrl: { type: String, default: '' },
});

const csrfToken = ref('');
onMounted(() => {
  csrfToken.value =
    document
      .querySelector('meta[name="csrf-token"]')
      ?.getAttribute('content') || '';
});
</script>

<template>
  <form class="flex flex-col" method="POST" action="/omniauth/google_oauth2">
    <input type="hidden" name="authenticity_token" :value="csrfToken" />
    <input
      v-if="redirectUrl"
      type="hidden"
      name="redirect_url"
      :value="redirectUrl"
    />
    <input
      v-if="ssoAccountId"
      type="hidden"
      name="sso_account_id"
      :value="ssoAccountId"
    />
    <input
      v-if="ssoConversationId"
      type="hidden"
      name="sso_conversation_id"
      :value="ssoConversationId"
    />
    <Button type="submit" size="sm" intent="secondary" class="w-full">
      <span class="i-logos-google-icon size-4 shrink-0" aria-hidden="true" />
      <span>
        <slot>{{ $t('LOGIN.OAUTH.GOOGLE_LOGIN') }}</slot>
      </span>
    </Button>
  </form>
</template>
