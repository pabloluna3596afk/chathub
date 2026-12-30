<script setup>
import { useAlert } from 'dashboard/composables';
import { useUISettings } from 'dashboard/composables/useUISettings';
import { computed, ref, watch, nextTick } from 'vue';
import { useI18n } from 'vue-i18n';
import { useStore, useMapGetter } from 'dashboard/composables/store';
import SaveBar from 'dashboard/components-next/SaveBar.vue';
import { useFontSize } from 'dashboard/composables/useFontSize';
import { useBranding } from 'shared/composables/useBranding';
import { clearCookiesOnLogout } from 'dashboard/store/utils/api.js';
import { copyTextToClipboard } from 'shared/helpers/clipboard';
import { parseAPIErrorResponse } from 'dashboard/store/utils/api';
import { parseBoolean } from '@chatwoot/utils';
import UserProfilePicture from './UserProfilePicture.vue';
import UserBasicDetails from './UserBasicDetails.vue';
import MessageSignature from './MessageSignature.vue';
import FontSize from './FontSize.vue';
import ChatCanvas from './ChatCanvas.vue';
import UserLanguageSelect from './UserLanguageSelect.vue';
import ChangePassword from './ChangePassword.vue';
import NotificationPreferences from './NotificationPreferences.vue';
import AudioNotifications from './AudioNotifications.vue';
import SectionLayout from '../account/components/SectionLayout.vue';
import BaseSettingsHeader from '../components/BaseSettingsHeader.vue';
import AccessToken from './AccessToken.vue';
import MfaSettingsCard from './MfaSettingsCard.vue';
import ActiveSessions from './ActiveSessions.vue';
import Policy from 'dashboard/components/policy.vue';
import RadioCard from 'dashboard/components-next/radioCard/RadioCard.vue';
import {
  ROLES,
  CONVERSATION_PERMISSIONS,
} from 'dashboard/constants/permissions.js';

const { t } = useI18n();
const store = useStore();
const { isEditorHotKeyEnabled, updateUISettings } = useUISettings();
const { currentFontSize, updateFontSize } = useFontSize();
const { replaceInstallationName } = useBranding();
const currentUser = useMapGetter('getCurrentUser');
const globalConfig = useMapGetter('globalConfig/get');
const isOnChatwootCloud = useMapGetter('globalConfig/isOnChatwootCloud');
const basicDetails = ref(null);
const signatureEditor = ref(null);
const avatarFile = ref('');
const avatarUrl = ref('');
const name = ref('');
const displayName = ref('');
const email = ref('');
const messageSignature = ref('');
const saving = ref(false);
const saveError = ref('');
const hasChanges = computed(() =>
  Boolean(
    avatarFile.value ||
      basicDetails.value?.hasChanges ||
      signatureEditor.value?.hasChanges
  )
);
const notificationPermissions = [...ROLES, ...CONVERSATION_PERMISSIONS];
watch(hasChanges, dirty => {
  if (!dirty) saveError.value = '';
});
const audioNotificationPermissions = notificationPermissions;
const hotKeys = computed(() => [
  {
    key: 'enter',
    title: t('PROFILE_SETTINGS.FORM.SEND_MESSAGE.CARD.ENTER_KEY.HEADING'),
    description: t('PROFILE_SETTINGS.FORM.SEND_MESSAGE.CARD.ENTER_KEY.CONTENT'),
    lightImage: '/assets/images/dashboard/profile/hot-key-enter.svg',
    darkImage: '/assets/images/dashboard/profile/hot-key-enter-dark.svg',
  },
  {
    key: 'cmd_enter',
    title: t('PROFILE_SETTINGS.FORM.SEND_MESSAGE.CARD.CMD_ENTER_KEY.HEADING'),
    description: t(
      'PROFILE_SETTINGS.FORM.SEND_MESSAGE.CARD.CMD_ENTER_KEY.CONTENT'
    ),
    lightImage: '/assets/images/dashboard/profile/hot-key-ctrl-enter.svg',
    darkImage: '/assets/images/dashboard/profile/hot-key-ctrl-enter-dark.svg',
  },
]);
const apiAndWebhooksEnabled = computed(
  () =>
    !isOnChatwootCloud.value ||
    currentUser.value.accounts.some(account => account.api_and_webhooks)
);
const accessTokenDescription = computed(() =>
  apiAndWebhooksEnabled.value
    ? replaceInstallationName(t('PROFILE_SETTINGS.FORM.ACCESS_TOKEN.NOTE'))
    : t('PROFILE_SETTINGS.FORM.ACCESS_TOKEN.PAID_PLAN_NOTE')
);
const isMfaEnabled = computed(() =>
  parseBoolean(window.chatwootConfig?.isMfaEnabled)
);

const initializeUser = () => {
  name.value = currentUser.value.name;
  email.value = currentUser.value.email;
  displayName.value = currentUser.value.display_name ?? '';
  messageSignature.value = currentUser.value.message_signature ?? '';
  avatarUrl.value = currentUser.value.avatar_url;
};
watch(
  () => currentUser.value.id,
  id => {
    if (id) initializeUser();
  },
  { immediate: true }
);
const discard = async () => {
  initializeUser();
  avatarFile.value = '';
  saveError.value = '';
  await nextTick();
  basicDetails.value.reset();
  signatureEditor.value.reset();
};
const save = async () => {
  if (saving.value || !hasChanges.value) return;
  if (!(await basicDetails.value.validate())) return;
  const { currentPassword, ...details } = basicDetails.value.values;
  const hasEmailChanged =
    details.email.trim().toLowerCase() !== email.value.toLowerCase();
  const payload = {
    ...details,
    message_signature: signatureEditor.value.hasChanges
      ? signatureEditor.value.prepare()
      : undefined,
    avatar: avatarFile.value,
    current_password: hasEmailChanged ? currentPassword : undefined,
  };
  saving.value = true;
  saveError.value = '';
  try {
    await store.dispatch('updateProfile', payload);
    initializeUser();
    avatarFile.value = '';
    await nextTick();
    basicDetails.value.reset();
    signatureEditor.value.reset();
    useAlert(
      hasEmailChanged
        ? t('PROFILE_SETTINGS.AFTER_EMAIL_CHANGED')
        : t('PROFILE_SETTINGS.UPDATE_SUCCESS')
    );
    if (hasEmailChanged) clearCookiesOnLogout();
  } catch (error) {
    saveError.value =
      parseAPIErrorResponse(error) || t('PROFILE_SETTINGS.SAVE_ERROR');
  } finally {
    saving.value = false;
  }
};
const updateProfilePicture = ({ file, url }) => {
  avatarFile.value = file;
  avatarUrl.value = url;
};
const deleteProfilePicture = async () => {
  try {
    await store.dispatch('deleteAvatar');
    avatarUrl.value = '';
    avatarFile.value = '';
    useAlert(t('PROFILE_SETTINGS.AVATAR_DELETE_SUCCESS'));
  } catch {
    useAlert(t('PROFILE_SETTINGS.AVATAR_DELETE_FAILED'));
  }
};
const toggleHotKey = async key => {
  const saved = await updateUISettings(
    { editor_message_key: key },
    { waitForServer: true }
  );
  useAlert(
    saved
      ? t('PROFILE_SETTINGS.FORM.SEND_MESSAGE.UPDATE_SUCCESS')
      : t('PROFILE_SETTINGS.FORM.API.UPDATE_ERROR')
  );
};
const onCopyToken = async value => {
  if (!apiAndWebhooksEnabled.value) return;
  await copyTextToClipboard(value);
  useAlert(t('COMPONENTS.CODE.COPY_SUCCESSFUL'));
};
const resetAccessToken = async () => {
  if (!apiAndWebhooksEnabled.value) return;
  const success = await store.dispatch('resetAccessToken');
  useAlert(
    success
      ? t('PROFILE_SETTINGS.FORM.ACCESS_TOKEN.RESET_SUCCESS')
      : t('PROFILE_SETTINGS.FORM.ACCESS_TOKEN.RESET_ERROR')
  );
};
</script>

<template>
  <div class="grid min-h-full max-w-2xl ltr:mr-auto rtl:ml-auto">
    <BaseSettingsHeader
      :title="$t('PROFILE_SETTINGS.TITLE')"
      description=""
      class="py-3.5"
    />
    <SectionLayout title="" description="" class="!pt-0">
      <fieldset
        :disabled="saving"
        :inert="saving"
        class="flex min-w-0 flex-col gap-6"
      >
        <UserProfilePicture
          :src="avatarUrl"
          :name="name"
          @change="updateProfilePicture"
          @delete="deleteProfilePicture"
        />
        <UserBasicDetails
          ref="basicDetails"
          embedded
          :name="name"
          :display-name="displayName"
          :email="email"
          :email-enabled="!globalConfig.disableUserProfileUpdate"
          @update-user="save"
        />
      </fieldset>
    </SectionLayout>
    <SectionLayout
      with-border
      :title="$t('PROFILE_SETTINGS.FORM.INTERFACE_SECTION.TITLE')"
      :description="
        replaceInstallationName(
          $t('PROFILE_SETTINGS.FORM.INTERFACE_SECTION.NOTE')
        )
      "
    >
      <div class="flex flex-col gap-6 items-start">
        <FontSize
          :value="currentFontSize"
          :label="$t('PROFILE_SETTINGS.FORM.INTERFACE_SECTION.FONT_SIZE.TITLE')"
          :description="
            $t('PROFILE_SETTINGS.FORM.INTERFACE_SECTION.FONT_SIZE.NOTE')
          "
          @change="updateFontSize"
        />
        <div class="flex flex-col gap-2 w-full">
          <div>
            <label class="text-n-gray-12 font-medium leading-6 text-sm">
              {{
                $t('PROFILE_SETTINGS.FORM.INTERFACE_SECTION.CHAT_CANVAS.TITLE')
              }}
            </label>
            <p class="text-n-gray-11">
              {{
                $t('PROFILE_SETTINGS.FORM.INTERFACE_SECTION.CHAT_CANVAS.NOTE')
              }}
            </p>
          </div>
          <ChatCanvas />
        </div>
        <UserLanguageSelect
          :label="$t('PROFILE_SETTINGS.FORM.INTERFACE_SECTION.LANGUAGE.TITLE')"
          :description="
            $t('PROFILE_SETTINGS.FORM.INTERFACE_SECTION.LANGUAGE.NOTE')
          "
        />
      </div>
    </SectionLayout>
    <SectionLayout
      with-border
      :title="$t('PROFILE_SETTINGS.FORM.MESSAGE_SIGNATURE_SECTION.TITLE')"
      :description="$t('PROFILE_SETTINGS.FORM.MESSAGE_SIGNATURE_SECTION.NOTE')"
    >
      <fieldset :disabled="saving" :inert="saving" class="min-w-0">
        <MessageSignature
          ref="signatureEditor"
          embedded
          :message-signature="messageSignature"
          @save="save"
        />
      </fieldset>
    </SectionLayout>
    <SectionLayout
      with-border
      :title="$t('PROFILE_SETTINGS.FORM.SEND_MESSAGE.TITLE')"
      :description="$t('PROFILE_SETTINGS.FORM.SEND_MESSAGE.NOTE')"
    >
      <div
        class="flex flex-col justify-between w-full gap-5 sm:gap-4 sm:flex-row"
      >
        <RadioCard
          v-for="hotKey in hotKeys"
          :id="hotKey.key"
          :key="hotKey.key"
          :label="hotKey.title"
          :description="hotKey.description"
          :is-active="isEditorHotKeyEnabled(hotKey.key)"
          class="sm:flex-1"
          @select="toggleHotKey"
        >
          <img
            :src="hotKey.lightImage"
            :alt="`Light themed image for ${hotKey.title}`"
            class="block object-cover w-full dark:hidden"
          />
          <img
            :src="hotKey.darkImage"
            :alt="`Dark themed image for ${hotKey.title}`"
            class="hidden object-cover w-full dark:block"
          />
        </RadioCard>
      </div>
    </SectionLayout>
    <SectionLayout
      v-if="!globalConfig.disableUserProfileUpdate"
      with-border
      :title="$t('PROFILE_SETTINGS.FORM.PASSWORD_SECTION.TITLE')"
      description=""
    >
      <ChangePassword />
    </SectionLayout>
    <SectionLayout
      v-if="isMfaEnabled"
      with-border
      :title="$t('PROFILE_SETTINGS.FORM.SECURITY_SECTION.TITLE')"
      :description="$t('PROFILE_SETTINGS.FORM.SECURITY_SECTION.NOTE')"
    >
      <MfaSettingsCard />
    </SectionLayout>
    <SectionLayout
      with-border
      :title="$t('PROFILE_SETTINGS.FORM.SESSIONS_SECTION.TITLE')"
      :description="$t('PROFILE_SETTINGS.FORM.SESSIONS_SECTION.NOTE')"
    >
      <ActiveSessions />
    </SectionLayout>
    <Policy :permissions="audioNotificationPermissions">
      <SectionLayout
        with-border
        :title="$t('PROFILE_SETTINGS.FORM.AUDIO_NOTIFICATIONS_SECTION.TITLE')"
        :description="
          $t('PROFILE_SETTINGS.FORM.AUDIO_NOTIFICATIONS_SECTION.NOTE')
        "
      >
        <AudioNotifications />
      </SectionLayout>
    </Policy>
    <Policy :permissions="notificationPermissions">
      <SectionLayout
        with-border
        :title="$t('PROFILE_SETTINGS.FORM.NOTIFICATIONS.TITLE')"
        description=""
      >
        <NotificationPreferences />
      </SectionLayout>
    </Policy>
    <SectionLayout
      with-border
      :title="$t('PROFILE_SETTINGS.FORM.ACCESS_TOKEN.TITLE')"
      :description="accessTokenDescription"
    >
      <AccessToken
        :value="currentUser.access_token"
        :disabled="!apiAndWebhooksEnabled"
        @on-copy="onCopyToken"
        @on-reset="resetAccessToken"
      />
    </SectionLayout>
    <SaveBar
      :has-changes="hasChanges"
      :saving="saving"
      :error="saveError"
      @save="save"
      @discard="discard"
    />
  </div>
</template>
