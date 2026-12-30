import { shallowMount } from '@vue/test-utils';
import InboxSelector from './InboxSelector.vue';
import DropdownMenu from 'dashboard/components-next/dropdown-menu/DropdownMenu.vue';
import Spinner from 'dashboard/components-next/spinner/Spinner.vue';

vi.mock('vue-i18n', () => ({ useI18n: () => ({ t: key => key }) }));

it('waits for inbox details before opening an already requested menu', async () => {
  const wrapper = shallowMount(InboxSelector, {
    props: {
      selectedContact: { id: 7 },
      showInboxesDropdown: true,
      isFetchingInboxes: true,
      contactableInboxesList: [{ id: 12, label: 'Twilio', value: 12 }],
    },
  });
  expect(wrapper.findComponent(Spinner).exists()).toBe(true);
  expect(wrapper.findComponent(DropdownMenu).exists()).toBe(false);
  await wrapper.setProps({ isFetchingInboxes: false });
  expect(wrapper.findComponent(Spinner).exists()).toBe(false);
  expect(wrapper.getComponent(DropdownMenu).props('menuItems')).toEqual([
    { id: 12, label: 'Twilio', value: 12 },
  ]);
  wrapper.getComponent(DropdownMenu).vm.$emit('action', { id: 12 });
  expect(wrapper.emitted('handleInboxAction')).toEqual([[{ id: 12 }]]);
  wrapper.unmount();
});
