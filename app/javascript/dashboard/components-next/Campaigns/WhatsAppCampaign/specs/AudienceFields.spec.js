import { shallowMount, flushPromises } from '@vue/test-utils';
import { ref } from 'vue';
import { createI18n } from 'vue-i18n';
import AudienceFields from '../AudienceFields.vue';
import TagMultiSelectComboBox from 'dashboard/components-next/combobox/TagMultiSelectComboBox.vue';
import ContactAPI from 'dashboard/api/contacts';
import en from 'dashboard/i18n/locale/en/campaign.json';

vi.mock('dashboard/api/contacts', () => ({ default: { get: vi.fn() } }));
vi.mock('dashboard/composables/useTemplateBindings', () => ({
  useTemplateBindings: () => ({ bindings: ref([]) }),
}));

describe('audience result states', () => {
  it('keeps the last result while updating, does not repeat the label and offers retry beside errors', async () => {
    ContactAPI.get.mockResolvedValue({ data: { meta: { count: 2 } } });
    const wrapper = shallowMount(AudienceFields, {
      props: {
        modelValue: [1],
        labels: [{ id: 1, title: 'Audience' }],
        audiencePreview: {
          total: 2,
          delivery: { receivable: 1, omissions: [], complete: true },
        },
      },
      global: {
        plugins: [
          createI18n({ legacy: false, locale: 'en', messages: { en } }),
        ],
      },
    });
    await flushPromises();
    expect(ContactAPI.get).not.toHaveBeenCalled();
    await wrapper.setProps({ isLoading: true });
    expect(wrapper.text()).toContain('1 of 2 contacts will receive it.');
    expect(wrapper.text()).toContain('Updating');
    expect(
      wrapper.findComponent(TagMultiSelectComboBox).props('showSelection')
    ).toBe(false);
    await wrapper.setProps({ isLoading: false, hasError: true });
    expect(wrapper.text()).toContain('Could not update the audience.');
    expect(wrapper.text()).toContain('1 of 2');
    wrapper
      .findAllComponents({ name: 'Button' })
      .find(button => button.props('label') === 'Retry')
      .vm.$emit('click');
    expect(wrapper.emitted('retry')).toHaveLength(1);
    await wrapper.setProps({
      hasError: false,
      isLoading: true,
      audiencePreview: {
        total: 10,
        delivery: {
          processed: 4,
          receivable: 2,
          complete: false,
          omissions: [],
        },
      },
    });
    expect(wrapper.text()).toContain('Counting');
    expect(wrapper.text()).toContain('4 of 10');
    expect(wrapper.text()).not.toContain('will receive');
    wrapper.unmount();
  });
});
