import { mount } from '@vue/test-utils';
import DialogFormFooter from './DialogFormFooter.vue';

describe('DialogFormFooter', () => {
  it('aligns its buttons to the right without stretching them', () => {
    const wrapper = mount(DialogFormFooter, {
      slots: { default: '<button>Cancel</button><button>Save</button>' },
    });
    expect(wrapper.classes()).toContain('justify-end');
    expect(wrapper.classes()).not.toContain('justify-between');
    expect(wrapper.findAll('button')).toHaveLength(2);
  });
});
