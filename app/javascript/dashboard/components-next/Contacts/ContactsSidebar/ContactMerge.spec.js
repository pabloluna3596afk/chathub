import { shallowMount } from '@vue/test-utils';
import { ref } from 'vue';
import ContactMerge from './ContactMerge.vue';
import ContactMergeForm from '../ContactsForm/ContactMergeForm.vue';
import Button from 'dashboard/components-next/button/Button.vue';

vi.mock('dashboard/composables/store', () => ({
  useStore: () => ({ dispatch: vi.fn() }),
  useMapGetter: () => ref({ isMerging: false }),
}));
vi.mock('vue-router', () => ({
  useRoute: () => ({ params: { contactId: '8' } }),
}));
vi.mock('dashboard/composables', () => ({
  useAlert: vi.fn(),
  useTrack: vi.fn(),
}));

describe('cancel contact merge', () => {
  it.each([null, 9])(
    'closes on the first cancel with selected contact %s',
    async primaryContactId => {
      const wrapper = shallowMount(ContactMerge, {
        props: { selectedContact: { id: 8 } },
        global: { mocks: { $t: key => key } },
      });
      await wrapper
        .findComponent(ContactMergeForm)
        .vm.$emit('update:primaryContactId', primaryContactId);
      await wrapper.findAllComponents(Button)[0].vm.$emit('click');
      expect(wrapper.emitted('resetTab')).toHaveLength(1);
      expect(
        wrapper.findComponent(ContactMergeForm).props('primaryContactId')
      ).toBe(null);
    }
  );
});
