import { reactive, toRef, unref, watch } from 'vue';

// Lives in memory only: a reload or a sign-out starts clean.
const states = reactive({});

const currentAccountId = () =>
  window.location.pathname.match(/\/app\/accounts\/(\d+)/)?.[1] || '';

/**
 * A ref that outlives the page, so a list keeps its search and filters when the
 * person comes back to it. Each account has its own values.
 *
 * @param {string} key - Unique name of the value, like `labels.search`.
 * @param {string|number} defaultValue - Value on the first visit.
 * @param {Object} [config]
 * @param {import('vue').Ref<Array<{value: any}>>} [config.options] - Choices of the
 *   filter. A saved choice that no longer exists goes back to the default.
 */
export function useSessionListState(key, defaultValue = '', { options } = {}) {
  const stateKey = `${currentAccountId()}:${key}`;
  if (!(stateKey in states)) states[stateKey] = defaultValue;
  const state = toRef(states, stateKey);

  if (options) {
    watch(
      () => unref(options),
      choices => {
        // Only the "all" choice means the records are still loading.
        if (choices.length < 2) return;
        if (!choices.some(({ value }) => value === state.value)) {
          state.value = defaultValue;
        }
      },
      { immediate: true }
    );
  }

  return state;
}

export const resetSessionListState = () => {
  Object.keys(states).forEach(key => delete states[key]);
};
