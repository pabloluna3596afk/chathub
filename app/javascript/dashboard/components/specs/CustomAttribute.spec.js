import { mount, shallowMount } from '@vue/test-utils';
import CustomAttribute from '../CustomAttribute.vue';

const mountAttribute = props =>
  shallowMount(CustomAttribute, {
    props: { label: 'Label', attributeKey: 'key', showActions: true, ...props },
    global: {
      stubs: { OutlinedAttributeField: false },
      mocks: { $t: key => key },
      directives: { onClickaway: {}, tooltip: {} },
    },
  });

describe('CustomAttribute copy', () => {
  it('copies a date as it is displayed', () => {
    const value = '1967-05-07T22:00:00.000Z';
    const wrapper = mountAttribute({ attributeType: 'date', value });

    wrapper.vm.onCopy();

    expect(wrapper.emitted('copy')[0]).toEqual([
      new Date(value).toLocaleDateString(),
    ]);
  });

  it('copies a text value unchanged', () => {
    const wrapper = mountAttribute({
      attributeType: 'text',
      value: 'INV-2026-0417',
    });

    wrapper.vm.onCopy();

    expect(wrapper.emitted('copy')[0]).toEqual(['INV-2026-0417']);
  });
});

describe('CustomAttribute link', () => {
  it('links an http(s) value', () => {
    const value = 'https://www.chatwoot.com/pricing';
    const wrapper = mountAttribute({ attributeType: 'link', value });

    expect(wrapper.vm.hrefURL).toBe(value);
    expect(wrapper.find('a').attributes('href')).toBe(value);
  });

  it('does not link a multiline value that starts with another protocol', () => {
    const value = 'data:text/html,hi\nhttps://www.chatwoot.com';
    const wrapper = mountAttribute({ attributeType: 'link', value });

    expect(wrapper.vm.hrefURL).toBe('');
    expect(wrapper.find('a').exists()).toBe(false);
    expect(wrapper.text()).toContain('https://www.chatwoot.com');
  });
});

describe('instant boolean attribute', () => {
  it('emits the existing update contract on click and displays the confirmed value', async () => {
    const wrapper = mount(CustomAttribute, {
      props: {
        label: 'Confirmed',
        attributeKey: 'confirmed',
        attributeType: 'checkbox',
        value: false,
      },
    });
    const control = wrapper.get('[role=switch]');
    expect(control.attributes('aria-label')).toBe('Confirmed');
    await control.trigger('click');
    expect(wrapper.emitted('update')).toEqual([['confirmed', true]]);
    expect(control.attributes('aria-checked')).toBe('false');
    await wrapper.setProps({ value: true });
    expect(control.attributes('aria-checked')).toBe('true');
    wrapper.unmount();
  });

  it('disables the switch for a read-only attribute', async () => {
    const wrapper = mount(CustomAttribute, {
      props: {
        label: 'Confirmed',
        attributeKey: 'confirmed',
        attributeType: 'checkbox',
        value: false,
        readOnly: true,
      },
    });
    await wrapper.get('[role=switch]').trigger('click');
    expect(wrapper.emitted('update')).toBeUndefined();
    wrapper.unmount();
  });
});
