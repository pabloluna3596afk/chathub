import { mount } from '@vue/test-utils';
import AuthChoiceCard from './AuthChoiceCard.vue';

const POINTER_GUARD =
  '[html:not([data-input-modality=pointer])_.peer:focus-visible~&]';

describe('AuthChoiceCard focus ring', () => {
  it('draws the keyboard ring only when the last input was not a pointer', () => {
    const wrapper = mount(AuthChoiceCard, {
      props: {
        name: 'size',
        value: 'a',
        label: 'A',
        description: 'Option A',
        icon: 'i-lucide-user',
        modelValue: 'a',
      },
    });
    const classes = wrapper.get('input + span').classes();
    expect(classes).toContain(`${POINTER_GUARD}:outline`);
    expect(classes).toContain(`${POINTER_GUARD}:outline-n-brand`);
    expect(classes.some(name => name.startsWith('peer-focus-visible'))).toBe(
      false
    );
  });
});
