<script setup>
import { computed, ref } from 'vue';
import { useAccount } from 'dashboard/composables/useAccount';
import { useMapGetter } from 'dashboard/composables/store';
import { useI18n } from 'vue-i18n';
import ButtonNext from 'next/button/Button.vue';
import Icon from 'next/icon/Icon.vue';
import Logo from 'next/icon/Logo.vue';

import {
  DropdownContainer,
  DropdownBody,
  DropdownSection,
  DropdownItem,
} from 'next/dropdown-menu/base';

defineProps({
  isCollapsed: {
    type: Boolean,
    default: false,
  },
});

const emit = defineEmits(['showCreateAccountModal']);

const { t } = useI18n();
const { accountId, currentAccount } = useAccount();
const currentUser = useMapGetter('getCurrentUser');
const globalConfig = useMapGetter('globalConfig/get');

const userAccounts = useMapGetter('getUserAccounts');
const accountMenu = ref(null);

const showAccountSwitcher = computed(
  () => userAccounts.value.length > 1 && currentAccount.value.name
);

const sortedCurrentUserAccounts = computed(() => {
  return [...(currentUser.value.accounts || [])].sort((a, b) =>
    a.name.localeCompare(b.name)
  );
});

const roleLabel = account =>
  account.custom_role_id
    ? account.custom_role.name
    : t(`AGENT_MGMT.AGENT_TYPES.${account.role.toUpperCase()}`);

const currentMembership = computed(() =>
  currentUser.value.accounts.find(account => account.id === accountId.value)
);

const onChangeAccount = newId => {
  const accountUrl = `/app/accounts/${newId}/dashboard`;
  window.location.href = accountUrl;
};

const emitNewAccount = () => {
  emit('showCreateAccountModal');
};
</script>

<template>
  <DropdownContainer ref="accountMenu" @keydown.esc="accountMenu.close()">
    <template #trigger="{ toggle, isOpen }">
      <!-- Collapsed view: Logo trigger -->
      <button
        v-if="isCollapsed"
        class="grid flex-shrink-0 place-content-center p-2 rounded-lg cursor-pointer hover:bg-n-alpha-1"
        :class="{ 'bg-n-alpha-1': isOpen }"
        :title="currentAccount.name"
        @click="toggle"
      >
        <Logo class="size-7" />
      </button>
      <!-- Expanded view: Account name trigger -->
      <button
        v-else
        id="sidebar-account-switcher"
        :data-account-id="accountId"
        :aria-haspopup="showAccountSwitcher ? 'menu' : undefined"
        :aria-expanded="showAccountSwitcher ? isOpen : undefined"
        class="flex items-start gap-0.5 w-full rounded-lg px-0 py-1 focus-visible:outline focus-visible:outline-2 focus-visible:outline-n-blue-9"
        :class="[
          isOpen && 'bg-n-alpha-1',
          showAccountSwitcher
            ? 'hover:bg-n-alpha-1 cursor-pointer'
            : 'cursor-default',
        ]"
        @click="() => showAccountSwitcher && toggle()"
      >
        <Logo class="size-5 shrink-0" />
        <span
          class="flex flex-1 flex-col min-w-0 text-start"
          aria-live="polite"
        >
          <span
            class="truncate text-sm font-medium leading-5 text-n-slate-12"
            :title="currentAccount.name"
          >
            {{ currentAccount.name }}
          </span>
          <span
            v-if="currentMembership"
            class="text-xs leading-4 text-n-slate-11 whitespace-normal break-normal"
          >
            {{ roleLabel(currentMembership) }}
          </span>
        </span>

        <span
          v-if="showAccountSwitcher"
          aria-hidden="true"
          class="i-lucide-chevron-down mt-1 size-3 text-n-slate-11 shrink-0"
        />
      </button>
    </template>
    <DropdownBody
      v-if="showAccountSwitcher || isCollapsed"
      class="w-80 max-w-[calc(100vw-2rem)] z-50"
    >
      <DropdownSection :title="t('SIDEBAR_ITEMS.SWITCH_ACCOUNT')">
        <DropdownItem
          v-for="account in sortedCurrentUserAccounts"
          :id="`account-${account.id}`"
          :key="account.id"
          class="cursor-pointer"
          :click="() => onChangeAccount(account.id)"
        >
          <template #label>
            <div class="text-start flex min-w-0 flex-1 flex-col gap-1">
              <span
                class="text-n-slate-12 min-w-0 whitespace-normal break-normal"
                :title="account.name"
              >
                {{ account.name }}
              </span>
              <span
                class="text-xs text-n-slate-11 whitespace-normal break-normal"
                :title="roleLabel(account)"
              >
                {{ roleLabel(account) }}
              </span>
            </div>
            <Icon
              v-show="account.id === accountId"
              icon="i-lucide-check"
              class="text-n-blue-11 size-5 shrink-0 self-start"
            />
          </template>
        </DropdownItem>
      </DropdownSection>
      <DropdownItem v-if="globalConfig.createNewAccountFromDashboard">
        <ButtonNext
          color="slate"
          variant="faded"
          class="w-full"
          size="sm"
          @click="emitNewAccount"
        >
          {{ t('CREATE_ACCOUNT.NEW_ACCOUNT') }}
        </ButtonNext>
      </DropdownItem>
    </DropdownBody>
  </DropdownContainer>
</template>
