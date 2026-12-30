<script>
import { useVuelidate } from '@vuelidate/core';
import { required, minLength } from '@vuelidate/validators';
import { isValidPassword } from 'shared/helpers/Validators';
import AuthSplitLayout from '../../../components/Auth/AuthSplitLayout.vue';
import AuthHeading from '../../../components/Auth/AuthHeading.vue';
import AuthField from '../../../components/Auth/AuthField.vue';
import AuthFeedback from '../../../components/Auth/AuthFeedback.vue';
import PasswordRequirements from '../signup/components/Signup/PasswordRequirements.vue';
import { isRateLimited } from '../../../helpers/AuthHelper';
import NextButton from 'dashboard/components-next/button/Button.vue';
import { DEFAULT_REDIRECT_URL } from 'dashboard/constants/globals';
import { setNewPassword } from '../../../api/auth';

export default {
  components: {
    AuthSplitLayout,
    AuthHeading,
    AuthField,
    AuthFeedback,
    PasswordRequirements,
    NextButton,
  },
  props: {
    resetPasswordToken: { type: String, default: '' },
  },
  setup() {
    return { v$: useVuelidate() };
  },
  data() {
    return {
      // We need to initialize the component with any
      // properties that will be used in it
      credentials: {
        confirmPassword: '',
        password: '',
      },
      newPasswordAPI: {
        message: '',
        showLoading: false,
      },
    };
  },
  computed: {
    passwordError() {
      const { password } = this.v$.credentials;
      if (!password.$error) return '';
      return password.required.$invalid || password.minLength.$invalid
        ? this.$t('SET_NEW_PASSWORD.PASSWORD.ERROR')
        : this.$t('REGISTER.PASSWORD.IS_INVALID_PASSWORD');
    },
  },
  mounted() {
    // If url opened without token
    // redirect to login
    if (!this.resetPasswordToken) {
      window.location = DEFAULT_REDIRECT_URL;
    }
  },
  validations: {
    credentials: {
      password: {
        required,
        isValidPassword,
        minLength: minLength(6),
      },
      confirmPassword: {
        required,
        minLength: minLength(6),
        isEqPassword(value) {
          if (value !== this.credentials.password) {
            return false;
          }
          return true;
        },
      },
    },
  },
  methods: {
    showErrorMessage(message) {
      this.newPasswordAPI.showLoading = false;
      this.newPasswordAPI.message = message;
    },
    submitForm() {
      this.v$.$touch();
      if (this.v$.$invalid) return;
      this.newPasswordAPI.message = '';
      this.newPasswordAPI.showLoading = true;
      const credentials = {
        confirmPassword: this.credentials.confirmPassword,
        password: this.credentials.password,
        resetPasswordToken: this.resetPasswordToken,
      };
      setNewPassword(credentials)
        .then(user => {
          window.location = user?.redirectUrl || DEFAULT_REDIRECT_URL;
        })
        .catch(error => {
          this.showErrorMessage(
            isRateLimited(error)
              ? this.$t('LOGIN.API.TOO_MANY_REQUESTS')
              : error?.message || this.$t('SET_NEW_PASSWORD.API.ERROR_MESSAGE')
          );
        });
    },
  },
};
</script>

<template>
  <AuthSplitLayout
    :title="$t('LOGIN.MARKETING.TITLE')"
    :subtitle="$t('LOGIN.MARKETING.SUBTITLE')"
  >
    <AuthHeading :title="$t('SET_NEW_PASSWORD.TITLE')">
      {{ $t('SET_NEW_PASSWORD.DESCRIPTION') }}
    </AuthHeading>
    <form class="space-y-3.5" novalidate @submit.prevent="submitForm">
      <div>
        <AuthField
          id="password"
          v-model="credentials.password"
          compact
          name="password"
          type="password"
          autocomplete="new-password"
          required
          describedby="password-requirements"
          :label="$t('SET_NEW_PASSWORD.PASSWORD.LABEL')"
          :error="passwordError"
          @blur="credentials.password && v$.credentials.password.$touch()"
        />
        <PasswordRequirements
          id="password-requirements"
          :password="credentials.password"
        />
      </div>
      <AuthField
        id="confirm_password"
        v-model="credentials.confirmPassword"
        compact
        name="confirm_password"
        type="password"
        autocomplete="new-password"
        required
        :label="$t('SET_NEW_PASSWORD.CONFIRM_PASSWORD.LABEL')"
        :error="
          v$.credentials.confirmPassword.$error
            ? $t('SET_NEW_PASSWORD.CONFIRM_PASSWORD.ERROR')
            : ''
        "
        @blur="
          credentials.confirmPassword && v$.credentials.confirmPassword.$touch()
        "
      />
      <AuthFeedback v-if="newPasswordAPI.message" error>
        {{ newPasswordAPI.message }}
      </AuthFeedback>
      <NextButton
        size="sm"
        intent="primary"
        type="submit"
        data-testid="submit_button"
        class="w-full"
        :label="$t('SET_NEW_PASSWORD.SUBMIT')"
        :disabled="newPasswordAPI.showLoading"
        :is-loading="newPasswordAPI.showLoading"
      />
    </form>
  </AuthSplitLayout>
</template>
