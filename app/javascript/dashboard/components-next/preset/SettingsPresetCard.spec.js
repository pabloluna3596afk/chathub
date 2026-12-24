import { mount } from '@vue/test-utils';
import SettingsPresetCard from './SettingsPresetCard.vue';

const content = 'Tell us your order number so we can check it.';

const mountCard = (area, resource) =>
  mount(SettingsPresetCard, {
    props: {
      area,
      item: {
        id: 'order_status',
        group: 'store',
        title: 'Order status',
        description: content,
        resources: [resource],
      },
    },
    global: {
      mocks: { $t: key => key },
      directives: { tooltip: () => {} },
    },
  });

const occurrences = wrapper => wrapper.text().split(content).length - 1;

describe('SettingsPresetCard details', () => {
  it('does not repeat the reply text once it is open', async () => {
    const wrapper = mountCard('canned_responses', {
      kind: 'canned_responses',
      key: 'order_status',
      attributes: { short_code: 'order-status', content },
    });
    expect(occurrences(wrapper)).toBe(1);

    await wrapper.get('[aria-expanded]').trigger('click');

    expect(occurrences(wrapper)).toBe(1);
  });

  it('shows the whole attribute description once it is open', async () => {
    const wrapper = mountCard('attributes', {
      kind: 'attributes',
      key: 'order_number',
      attributes: {
        attribute_key: 'order_number',
        attribute_display_type: 'text',
      },
    });
    const description = () =>
      wrapper.findAll('span').find(node => node.text() === content);
    expect(description().classes()).toContain('truncate');

    await wrapper.get('[aria-expanded]').trigger('click');

    expect(description().classes()).toContain('whitespace-normal');
    expect(description().classes()).not.toContain('truncate');
  });
});
