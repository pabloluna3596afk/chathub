<script setup>
import AuthSplitLayout from '../../../components/Auth/AuthSplitLayout.vue';
import AuthHeading from '../../../components/Auth/AuthHeading.vue';
import ShopifyPendingNotice from '../../../components/Auth/ShopifyPendingNotice.vue';
import SignupForm from './components/Signup/Form.vue';
</script>

<template>
  <AuthSplitLayout
    :title="$t('REGISTER.MARKETING.TITLE')"
    :subtitle="$t('REGISTER.MARKETING.SUBTITLE')"
  >
    <AuthHeading :title="$t('REGISTER.TITLE')">
      {{ $t('REGISTER.HAVE_AN_ACCOUNT') }}
      <router-link to="/app/login" class="ui-link">
        {{ $t('REGISTER.SIGN_IN') }}
      </router-link>
    </AuthHeading>
    <ShopifyPendingNotice />
    <SignupForm />
  </AuthSplitLayout>
</template>
