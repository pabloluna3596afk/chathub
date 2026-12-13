import { mount } from '@vue/test-utils';
import { ref } from 'vue';
import BulkLabelActions from './BulkLabelActions.vue';

vi.mock('vue-i18n', () => ({ useI18n: () => ({ t: key => key }) }));
vi.mock('dashboard/composables/store', () => ({
  useMapGetter: () => ref([{ id: 1, title: 'vip', color: '#336699' }]),
}));
const options = {
  global: {
    provide: { compactConversationBulkActions: true },
    stubs: {
      NextButton: false,
      BulkActionMenu: {
        props: ['show', 'compact'],
        template: '<div v-if="show"><slot /></div>',
      },
      DropdownMenu: {
        props: ['menuItems'],
        emits: ['action'],
        template:
          '<div><button v-for="item in menuItems" :key="item.value" @click="$emit(\'action\', item)">{{ item.label }}</button><slot name="footer" /></div>',
      },
    },
  },
};

describe('bulk label confirmation', () => {
  let wrapper;
  beforeEach(() => {
    wrapper = mount(BulkLabelActions, options);
  });
  afterEach(() => wrapper.unmount());

  it('waits for confirmation after choosing a label', async () => {
    await wrapper
      .get('button[aria-label="BULK_ACTION.LABELS.ASSIGN_LABELS"]')
      .trigger('click');
    await wrapper
      .findAll('button')
      .find(b => b.text() === 'vip')
      .trigger('click');
    expect(wrapper.emitted('assign')).toBeUndefined();
    await wrapper
      .findAll('button')
      .find(b => b.text() === 'BULK_ACTION.LABELS.ASSIGN_SELECTED_LABELS')
      .trigger('click');
    expect(wrapper.emitted('assign')).toEqual([[['vip']]]);
  });

  it('prevents applying a selection if the toolbar becomes busy', async () => {
    await wrapper
      .get('button[aria-label="BULK_ACTION.LABELS.ASSIGN_LABELS"]')
      .trigger('click');
    await wrapper
      .findAll('button')
      .find(b => b.text() === 'vip')
      .trigger('click');
    await wrapper.setProps({ disabled: true });
    const apply = wrapper
      .findAll('button')
      .find(b => b.text() === 'BULK_ACTION.LABELS.ASSIGN_SELECTED_LABELS');
    expect(apply.element.disabled).toBe(true);
    await apply.trigger('click');
    expect(wrapper.emitted('assign')).toBeUndefined();
  });

  it('preserves the labeled contact control outside the compact toolbar', () => {
    const contact = mount(BulkLabelActions, {
      ...options,
      props: { type: 'contact' },
      global: { ...options.global, provide: {} },
    });
    expect(
      contact
        .get('button[aria-label="BULK_ACTION.CONTACT_LABELS.ASSIGN_LABELS"]')
        .text()
    ).toContain('BULK_ACTION.CONTACT_LABELS.ASSIGN_LABELS');
    contact.unmount();
  });
});
