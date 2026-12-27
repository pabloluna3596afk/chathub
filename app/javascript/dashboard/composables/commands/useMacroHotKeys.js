import { computed, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { useRoute } from 'vue-router';
import { useStore, useMapGetter } from 'dashboard/composables/store';
import { useMacroExecution } from 'dashboard/composables/useMacroExecution';
import { useOrderedMacros } from 'dashboard/composables/useOrderedMacros';
import { usePolicy } from 'dashboard/composables/usePolicy';
import { FEATURE_FLAGS } from 'dashboard/featureFlags';
import { ICON_ZAP } from 'dashboard/helper/commandbar/icons';
import {
  isAConversationRoute,
  isAInboxViewRoute,
} from 'dashboard/helper/routeHelpers';

export function useMacroHotKeys() {
  const { t } = useI18n();
  const store = useStore();
  const route = useRoute();

  const { orderedMacros } = useOrderedMacros();
  const { execute } = useMacroExecution();
  const { isFeatureFlagEnabled } = usePolicy();

  const currentChat = useMapGetter('getSelectedChat');

  const isMacrosAvailable = computed(
    () =>
      isFeatureFlagEnabled(FEATURE_FLAGS.MACROS) &&
      Boolean(currentChat.value?.id) &&
      (isAConversationRoute(route.name) || isAInboxViewRoute(route.name))
  );

  watch(
    isMacrosAvailable,
    isActive => {
      if (isActive && !orderedMacros.value.length) store.dispatch('macros/get');
    },
    { immediate: true }
  );

  const macroHotKeys = computed(() => {
    if (!isMacrosAvailable.value || !orderedMacros.value.length) {
      return [];
    }

    const options = orderedMacros.value.map(macro => ({
      id: `macro-${macro.id}`,
      title: macro.name,
      parent: 'execute_a_macro',
      section: t('COMMAND_BAR.SECTIONS.EXECUTE_MACRO'),
      icon: ICON_ZAP,
      handler: () => {
        execute(macro, currentChat.value.id);
      },
    }));

    return [
      {
        id: 'execute_a_macro',
        title: t('COMMAND_BAR.COMMANDS.EXECUTE_A_MACRO'),
        section: t('COMMAND_BAR.SECTIONS.CONVERSATION'),
        icon: ICON_ZAP,
        children: options.map(option => option.id),
      },
      ...options,
    ];
  });

  return {
    macroHotKeys,
  };
}
