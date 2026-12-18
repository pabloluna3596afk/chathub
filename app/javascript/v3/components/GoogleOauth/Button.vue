<script setup>
import { ref, onMounted } from 'vue';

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
    <button
      type="submit"
      class="relative flex h-14 w-full items-center justify-center rounded-full border border-n-weak bg-white px-12 text-center text-base font-medium text-n-slate-12 transition-colors hover:bg-n-slate-2 focus-visible:outline focus-visible:outline-2 focus-visible:outline-offset-4 focus-visible:outline-n-brand dark:border-n-slate-7 dark:text-n-black dark:hover:bg-n-slate-12"
    >
      <span
        class="i-logos-google-icon absolute start-5 size-5"
        aria-hidden="true"
      />
      <span>
        <slot>{{ $t('LOGIN.OAUTH.GOOGLE_LOGIN') }}</slot>
      </span>
    </button>
  </form>
</template>
