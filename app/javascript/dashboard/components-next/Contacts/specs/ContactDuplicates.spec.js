import { mount, flushPromises } from '@vue/test-utils';
import { createI18n } from 'vue-i18n';
import en from 'dashboard/i18n/locale/en/contact.json';
import es from 'dashboard/i18n/locale/es/contact.json';
import ContactAPI from 'dashboard/api/contacts';
import ContactDuplicates from '../ContactDuplicates.vue';
import ComboBox from 'dashboard/components-next/combobox/ComboBox.vue';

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
  props: {
    title: String,
    description: String,
    confirmButtonLabel: String,
    showConfirmButton: Boolean,
    bodyScroll: Boolean,
  },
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
    '<div v-if="opened" role="dialog"><form @submit.prevent="$emit(\'confirm\')"><h2>{{ title }}</h2><p>{{ description }}</p><slot/><slot name="footer"/></form></div>',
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

  it('labels a candidate without a readable name by its contact data', async () => {
    ContactAPI.duplicates.mockResolvedValue({
      data: { payload: [{ ...candidate, name: '🌸' }] },
    });
    const wrapper = render();
    await flushPromises();
    expect(wrapper.text()).toContain('d.rivera@local.test');
    expect(wrapper.text()).not.toContain('🌸');
  });

  it('compares one pair and requires a separate human confirmation before merging', async () => {
    ContactAPI.duplicates.mockResolvedValue({ data: { payload: [candidate] } });
    dispatch.mockResolvedValue();
    const wrapper = render();
    await flushPromises();
    expect(wrapper.text()).toContain('Posible duplicado');
    await wrapper.get('button').trigger('click');
    expect(wrapper.text()).toContain('daniela@local.test');
    expect(wrapper.text()).toContain('d.rivera@local.test');
    expect(wrapper.text()).toContain('+593991234567');
    expect(wrapper.text()).toContain('0912345678');
    expect(wrapper.text()).toContain('no se puede deshacer');
    expect(dispatch).not.toHaveBeenCalled();
    expect(
      wrapper.findAll('[role="dialog"] button').map(button => button.text())
    ).toContain('Revisar combinación');
    await wrapper.findAll('[role="dialog"] form')[0].trigger('submit');
    expect(dispatch).not.toHaveBeenCalled();
    await wrapper.findAll('[role="dialog"] form')[1].trigger('submit');
    await flushPromises();
    expect(dispatch).toHaveBeenCalledExactlyOnceWith('contacts/merge', {
      parentId: 1,
      childId: 2,
    });
    expect(wrapper.find('section').exists()).toBe(false);
  });

  it('keeps comparison open when unrelated contact data refreshes', async () => {
    ContactAPI.duplicates.mockResolvedValue({ data: { payload: [candidate] } });
    const wrapper = render();
    await flushPromises();
    await wrapper.get('button').trigger('click');
    const requestCount = ContactAPI.duplicates.mock.calls.length;

    await wrapper.setProps({
      contact: { ...contact, availabilityStatus: 'online' },
    });
    await flushPromises();

    expect(ContactAPI.duplicates).toHaveBeenCalledTimes(requestCount);
    expect(wrapper.find('[role="dialog"]').exists()).toBe(true);
    expect(wrapper.text()).toContain('d.rivera@local.test');
  });

  it('summarizes multiple candidates in one action and compares the selected identity', async () => {
    ContactAPI.duplicates.mockResolvedValue({
      data: {
        payload: [
          candidate,
          { ...candidate, id: 3, email: 'rivera.alternativo@local.test' },
        ],
      },
    });
    const wrapper = render();
    await flushPromises();
    expect(wrapper.text()).toContain('2 posibles duplicados');
    document.body.append(wrapper.element);
    expect(wrapper.get('button').text()).toBe('Ver');
    expect(
      wrapper.findAll('section > [data-testid="contact-duplicates-summary"]')
    ).toHaveLength(1);
    const picker = wrapper.getComponent(ComboBox);
    expect(picker.props('options').map(option => option.value)).toEqual([2, 3]);
    picker.vm.$emit('update:modelValue', 3);
    await flushPromises();
    expect(document.activeElement).toBe(wrapper.get('button').element);
    expect(wrapper.find('[role="dialog"]').text()).toContain(
      'rivera.alternativo@local.test'
    );
    expect(dispatch).not.toHaveBeenCalled();
    wrapper.unmount();
  });

  it('does not offer merging when the server denies permission', async () => {
    ContactAPI.duplicates.mockResolvedValue({
      data: { payload: [{ ...candidate, can_merge: false }] },
    });
    const wrapper = render();
    await flushPromises();
    await wrapper.get('button').trigger('click');
    expect(wrapper.text()).toContain('No tienes permiso');
    expect(
      wrapper.findAll('[role="dialog"] button').map(button => button.text())
    ).not.toContain('Revisar combinación');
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

    expect(wrapper.text()).toContain('+593991234568');
    expect(wrapper.get('button').attributes('aria-label')).toBe(
      'Comparar a +593991234568'
    );
    expect(wrapper.get('button').text()).toBe('Comparar');
  });

  it('uses the existing card and merge icon with a separate compare action', async () => {
    ContactAPI.duplicates.mockResolvedValue({ data: { payload: [candidate] } });
    const wrapper = render();
    await flushPromises();

    expect(wrapper.findComponent({ name: 'CardLayout' }).exists()).toBe(true);
    expect(wrapper.find('.i-lucide-git-merge').exists()).toBe(true);
    expect(wrapper.text()).toContain(candidate.name);
    expect(wrapper.get('button').text()).toBe('Comparar');
  });

  it('stacks whole contacts on narrow screens and uses the shared footer actions', async () => {
    ContactAPI.duplicates.mockResolvedValue({ data: { payload: [candidate] } });
    const wrapper = render();
    await flushPromises();
    await wrapper.get('button').trigger('click');

    expect(wrapper.find('table').exists()).toBe(false);
    expect(wrapper.get('.grid').classes()).toEqual(
      expect.arrayContaining(['grid-cols-1', 'md:grid-cols-2'])
    );
    expect(wrapper.findAll('dl')).toHaveLength(2);
    expect(wrapper.get('dd').classes()).toContain('break-normal');
    expect(
      wrapper.find('dd.truncate, dd.break-words, dd.break-all').exists()
    ).toBe(false);
    expect(wrapper.findComponent(DialogStub).props('bodyScroll')).toBe(true);
    const submit = wrapper.get('button[type="submit"]');
    expect(submit.element.parentElement.className).toContain('justify-end');
    expect(submit.classes()).toContain('max-md:flex-1');
    expect(submit.classes()).not.toContain('w-full');
  });
});
