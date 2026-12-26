import { ref } from 'vue';
import { mount, flushPromises } from '@vue/test-utils';
import { useAlert } from 'dashboard/composables';
import {
  useMapGetter,
  useStore,
  useStoreGetters,
} from 'dashboard/composables/store';
import CustomAttributes from './CustomAttributes.vue';
import CustomAttribute from 'dashboard/components/CustomAttribute.vue';

vi.mock('dashboard/composables/store');
vi.mock('dashboard/composables');
vi.mock('vue-router', () => ({ useRoute: () => ({ params: {} }) }));
vi.mock('dashboard/composables/useUISettings', () => ({
  SYSTEM_CATEGORY_SLUG: 'system',
  attributeCategorySlug: () => 'default',
  useUISettings: () => ({
    uiSettings: ref({}),
    updateUISettings: vi.fn(),
    isConversationSidebarCategoryVisible: () => true,
    conversationSidebarCategoryOrder: () => [],
  }),
}));

it('requests deletion of only the selected key from a stale conversation', async () => {
  const dispatch = vi.fn().mockResolvedValue(undefined);
  useStore.mockReturnValue({ dispatch });
  useMapGetter.mockReturnValue(ref(false));
  useStoreGetters.mockReturnValue({
    getSelectedChat: ref({
      id: 42,
      custom_attributes: { remove: 'old', keep: 'stale' },
    }),
    'attributes/getAttributesByModel': ref(() => [
      {
        attribute_key: 'remove',
        attribute_display_type: 'text',
        attribute_display_name: 'Remove',
      },
    ]),
  });
  const wrapper = mount(CustomAttributes, {
    props: { attributeFrom: 'conversation' },
    global: {
      stubs: {
        CustomAttribute: true,
        Draggable: {
          props: ['list'],
          template:
            '<div><template v-for="element in list"><slot name="item" :element="element" /></template></div>',
        },
      },
    },
  });
  wrapper.findComponent(CustomAttribute).vm.$emit('delete', 'remove');
  await flushPromises();
  expect(dispatch).toHaveBeenCalledWith('deleteCustomAttributes', {
    conversationId: 42,
    customAttributes: ['remove'],
  });
  wrapper.unmount();
});

it.each(['contact_attribute', 'conversation_attribute'])(
  'keeps the confirmed boolean and reports a failed instant %s update',
  async attributeType => {
    let rejectUpdate;
    const pending = new Promise((resolve, reject) => {
      rejectUpdate = reject;
    });
    const updateAction =
      attributeType === 'contact_attribute'
        ? 'contacts/update'
        : 'updateCustomAttributes';
    const dispatch = vi.fn(type =>
      type === updateAction ? pending : Promise.resolve()
    );
    useStore.mockReturnValue({ dispatch });
    useMapGetter.mockReturnValue(ref(false));
    useStoreGetters.mockReturnValue({
      getSelectedChat: ref({ id: 42, custom_attributes: { confirmed: false } }),
      'contacts/getContact': ref(() => ({
        custom_attributes: { confirmed: false },
      })),
      'attributes/getAttributesByModel': ref(() => [
        {
          attribute_key: 'confirmed',
          attribute_display_type: 'checkbox',
          attribute_display_name: 'Confirmed',
        },
      ]),
    });
    const wrapper = mount(CustomAttributes, {
      props: { attributeType, attributeFrom: 'conversation', contactId: 7 },
      global: {
        stubs: {
          UnverifiedLinkPrompt: {
            template: '<div />',
            methods: { interceptClick() {} },
          },
          Draggable: {
            props: ['list'],
            template:
              '<div><template v-for="element in list"><slot name="item" :element="element" /></template></div>',
          },
        },
      },
    });
    const control = wrapper.get('[role=switch]');
    await control.trigger('click');
    expect(dispatch).toHaveBeenCalledWith(
      updateAction,
      expect.objectContaining({ customAttributes: { confirmed: true } })
    );
    expect(useAlert).not.toHaveBeenCalledWith(
      'CUSTOM_ATTRIBUTES.FORM.UPDATE.SUCCESS'
    );
    rejectUpdate(new Error('Unavailable'));
    await flushPromises();
    expect(control.attributes('aria-checked')).toBe('false');
    expect(useAlert).toHaveBeenCalledWith(
      'CUSTOM_ATTRIBUTES.FORM.UPDATE.ERROR'
    );
    expect(useAlert).not.toHaveBeenCalledWith(
      'CUSTOM_ATTRIBUTES.FORM.UPDATE.SUCCESS'
    );
    wrapper.unmount();
  }
);
