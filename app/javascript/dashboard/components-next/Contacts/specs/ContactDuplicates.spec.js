import { mount, flushPromises } from '@vue/test-utils';
import { createI18n } from 'vue-i18n';
import en from 'dashboard/i18n/locale/en/contact.json';
import es from 'dashboard/i18n/locale/es/contact.json';
import ContactAPI from 'dashboard/api/contacts';
import ContactDuplicates from '../ContactDuplicates.vue';

const { dispatch } = vi.hoisted(() => ({ dispatch: vi.fn() }));
vi.mock('dashboard/composables/store', () => ({
  useStore: () => ({ dispatch }),
}));
vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));
vi.mock('dashboard/api/contacts', () => ({ default: { duplicates: vi.fn() } }));

const contact = {
  id: 1,
  name: 'Daniela Rivera',
  email: 'daniela@local.test',
  phoneNumber: '+593991234567',
  documentNumber: '0912345678',
};
const candidate = {
  id: 2,
  name: 'Daniela Rivera',
  email: 'd.rivera@local.test',
  can_merge: true,
};
const DialogStub = {
  props: ['title', 'description', 'confirmButtonLabel', 'showConfirmButton'],
  emits: ['confirm'],
  data: () => ({ opened: false }),
  methods: {
    open() {
      this.opened = true;
    },
    close() {
      this.opened = false;
    },
  },
  template:
    '<div v-if="opened" role="dialog"><h2>{{ title }}</h2><p>{{ description }}</p><slot/><button v-if="showConfirmButton !== false" @click="$emit(\'confirm\')">{{ confirmButtonLabel }}</button></div>',
};

describe('Contact duplicate suggestions', () => {
  const render = () =>
    mount(ContactDuplicates, {
      props: { contact },
      global: {
        plugins: [
          createI18n({ legacy: false, locale: 'es', messages: { en, es } }),
        ],
        stubs: {
          Dialog: DialogStub,
          Button: {
            props: ['label'],
            template: '<button>{{ label }}</button>',
          },
        },
      },
    });

  it('renders no section when the server returns no visible candidates', async () => {
    ContactAPI.duplicates.mockResolvedValue({ data: { payload: [] } });
    const wrapper = render();
    await flushPromises();
    expect(wrapper.find('section').exists()).toBe(false);
  });

  it('compares one pair and requires a separate human confirmation before merging', async () => {
    ContactAPI.duplicates.mockResolvedValue({ data: { payload: [candidate] } });
    dispatch.mockResolvedValue();
    const wrapper = render();
    await flushPromises();
    expect(wrapper.text()).toContain('Posibles duplicados · 1');
    await wrapper.get('button').trigger('click');
    expect(wrapper.text()).toContain('daniela@local.test');
    expect(wrapper.text()).toContain('d.rivera@local.test');
    expect(wrapper.text()).toContain('+593991234567');
    expect(wrapper.text()).toContain('0912345678');
    expect(wrapper.text()).toContain('no se puede deshacer');
    expect(dispatch).not.toHaveBeenCalled();
    await wrapper.findAll('[role="dialog"] button')[0].trigger('click');
    expect(dispatch).not.toHaveBeenCalled();
    await wrapper.findAll('[role="dialog"] button')[1].trigger('click');
    await flushPromises();
    expect(dispatch).toHaveBeenCalledExactlyOnceWith('contacts/merge', {
      parentId: 1,
      childId: 2,
    });
    expect(wrapper.find('section').exists()).toBe(false);
  });

  it('does not offer merging when the server denies permission', async () => {
    ContactAPI.duplicates.mockResolvedValue({
      data: { payload: [{ ...candidate, can_merge: false }] },
    });
    const wrapper = render();
    await flushPromises();
    await wrapper.get('button').trigger('click');
    expect(wrapper.text()).toContain('No tienes permiso');
    expect(wrapper.find('[role="dialog"] button').exists()).toBe(false);
  });

  it('ignores candidates returned after switching to another contact', async () => {
    let resolveFirst;
    ContactAPI.duplicates.mockReturnValueOnce(
      new Promise(resolve => {
        resolveFirst = resolve;
      })
    );
    ContactAPI.duplicates.mockResolvedValue({ data: { payload: [] } });
    const wrapper = render();
    await wrapper.setProps({ contact: { id: 3, name: 'Gabriel Ruiz' } });
    resolveFirst({ data: { payload: [candidate] } });
    await flushPromises();
    expect(wrapper.find('section').exists()).toBe(false);
  });

  it('identifies contacts without a name by their available identity field', async () => {
    ContactAPI.duplicates.mockResolvedValue({
      data: {
        payload: [
          { id: 2, name: null, phone_number: '+593991234568', can_merge: true },
        ],
      },
    });
    const wrapper = render();
    await flushPromises();

    expect(wrapper.get('button').text()).toBe('Comparar a +593991234568');
  });
});
