import { ref } from 'vue';
import { mount, flushPromises } from '@vue/test-utils';
import ContactEditDialog from './ContactEditDialog.vue';

const { dispatch } = vi.hoisted(() => ({ dispatch: vi.fn() }));
const contactOwnerEnabled = ref(false);

vi.mock('dashboard/composables/store', () => ({
  useStore: () => ({ dispatch }),
  useMapGetter: () => ref({ isUpdating: false }),
}));

vi.mock('dashboard/composables/useContactOwner', () => ({
  useContactOwner: () => ({ contactOwnerEnabled }),
}));

vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));
vi.mock('vue-i18n', () => ({ useI18n: () => ({ t: key => key }) }));

function mountDialog(assignedAgentId) {
  return mount(ContactEditDialog, {
    props: {
      selectedContact: {
        id: 9,
        name: 'Ana',
        assignedAgentId,
        assignedAgent: assignedAgentId ? { id: assignedAgentId } : null,
        customAttributes: { segment: 'customer' },
      },
    },
    global: {
      stubs: {
        Dialog: {
          name: 'Dialog',
          emits: ['confirm'],
          setup: (_, { expose }) => {
            expose({ close: vi.fn() });
          },
          template: '<div><slot /><slot name="footer" /></div>',
        },
        ContactsForm: {
          name: 'ContactsForm',
          emits: ['update'],
          template: '<div />',
        },
        Button: true,
        SaveStateButton: true,
      },
    },
  });
}

describe('ContactEditDialog owner payload', () => {
  beforeEach(() => {
    dispatch.mockResolvedValue();
    contactOwnerEnabled.value = false;
  });

  it.each([null, 17])(
    'omits owner fields when disabled, including saved value %s',
    async assignedAgentId => {
      const wrapper = mountDialog(assignedAgentId);
      await wrapper.findComponent({ name: 'ContactsForm' }).vm.$emit('update', {
        additionalAttributes: { city: 'Quito' },
      });
      await wrapper.findComponent({ name: 'Dialog' }).vm.$emit('confirm');
      await flushPromises();

      const payload = dispatch.mock.calls[0][1];
      expect(dispatch.mock.calls[0][0]).toBe('contacts/update');
      expect(payload).toMatchObject({
        id: 9,
        additionalAttributes: { city: 'Quito' },
      });
      expect(payload).not.toHaveProperty('assignedAgentId');
      expect(payload).not.toHaveProperty('assignedAgent');
      expect(payload).not.toHaveProperty('customAttributes');
    }
  );

  it('preserves owner fields when enabled', async () => {
    contactOwnerEnabled.value = true;
    const wrapper = mountDialog(17);
    await wrapper.findComponent({ name: 'Dialog' }).vm.$emit('confirm');
    await flushPromises();

    expect(dispatch).toHaveBeenCalledWith(
      'contacts/update',
      expect.objectContaining({
        assignedAgentId: 17,
        assignedAgent: { id: 17 },
      })
    );
  });
});
