import { defineComponent, nextTick } from 'vue';
import { mount, enableAutoUnmount } from '@vue/test-utils';
import { createStore } from 'vuex';
import { getters as accountGetters } from 'dashboard/store/modules/accounts';
import { useContactOwner } from '../useContactOwner';

enableAutoUnmount(afterEach);

const Probe = defineComponent({
  setup: useContactOwner,
  template:
    '<div><span>{{ contactOwnerEnabled }}</span><i v-for="column in contactColumns" :key="column.key">{{ column.key }}</i></div>',
});

it('can render shared UI without a router or a store', () => {
  const wrapper = mount(Probe);
  expect(wrapper.get('span').text()).toBe('false');
  expect(wrapper.text()).not.toContain('assigned_agent');
});

it('keeps ownership disabled before account context and records are loaded', async () => {
  const store = createStore({
    state: () => ({}),
    modules: {
      accounts: {
        namespaced: true,
        state: () => ({ records: [] }),
        getters: accountGetters,
      },
    },
  });
  const wrapper = mount(Probe, { global: { plugins: [store] } });
  expect(wrapper.get('span').text()).toBe('false');

  store.state.route = { params: { accountId: '1' } };
  await nextTick();
  expect(wrapper.get('span').text()).toBe('false');

  store.state.accounts.records.push({ id: 1, contact_owner_enabled: true });
  await nextTick();
  expect(wrapper.get('span').text()).toBe('true');
  expect(wrapper.text()).toContain('assigned_agent');
});

it('tracks account changes and the effective API permission without a router', async () => {
  const store = createStore({
    state: () => ({ route: { params: { accountId: '1' } } }),
    modules: {
      accounts: {
        namespaced: true,
        state: () => ({
          records: [
            { id: 1, contact_owner_enabled: true },
            { id: 2, contact_owner_enabled: false },
          ],
        }),
        getters: accountGetters,
      },
    },
  });
  const wrapper = mount(Probe, { global: { plugins: [store] } });
  expect(wrapper.get('span').text()).toBe('true');

  store.state.route.params.accountId = '2';
  await nextTick();
  expect(wrapper.get('span').text()).toBe('false');
  expect(wrapper.text()).not.toContain('assigned_agent');

  store.state.route.params.accountId = '1';
  await nextTick();
  expect(wrapper.get('span').text()).toBe('true');

  store.state.accounts.records[0].contact_owner_enabled = false;
  await nextTick();
  expect(wrapper.get('span').text()).toBe('false');

  store.state.route = undefined;
  await nextTick();
  expect(wrapper.get('span').text()).toBe('false');
});
