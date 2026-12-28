import { mount, flushPromises } from '@vue/test-utils';
import { ref } from 'vue';
import ComboBox from '../TagMultiSelectComboBox.vue';
import Dropdown from '../ComboBoxDropdown.vue';

vi.mock('dashboard/composables/store', () => ({
  useMapGetter: () => ref(false),
}));
const options = [
  { value: 'a', label: 'Alpha' },
  { value: 'b', label: 'Beta' },
];
let wrapper;
afterEach(() => {
  wrapper?.unmount();
  document.body.innerHTML = '';
});

it('keeps the existing tag layout by default', () => {
  wrapper = mount(ComboBox, { props: { options, modelValue: ['a', 'b'] } });
  expect(wrapper.get('[role=button]').classes()).toContain('min-h-[42px]');
  expect(wrapper.get('[role=button]').text()).toContain('Alpha');
  expect(wrapper.get('[role=button]').text()).toContain('Beta');
  expect(wrapper.findComponent(Dropdown).props('chatMenu')).toBe(false);
});

it('uses the compact field and menu with a first value and count', () => {
  wrapper = mount(ComboBox, {
    props: {
      options,
      compact: true,
      modelValue: ['a', 'b'],
      ariaLabel: 'Products',
    },
  });
  expect(wrapper.get('[role=button]').classes()).toContain('h-8');
  expect(wrapper.get('[role=button]').text()).toBe('Alpha +1');
  expect(wrapper.get('[role=button]').attributes('aria-label')).toBe(
    'Products'
  );
  expect(wrapper.findComponent(Dropdown).props('chatMenu')).toBe(true);
});

it('emits a fresh array so conditional branches see the previous selection', async () => {
  const original = ['a'];
  wrapper = mount(ComboBox, {
    props: { options, compact: true, modelValue: original },
  });
  wrapper.findComponent(Dropdown).vm.$emit('select', options[1]);
  await flushPromises();
  expect(original).toEqual(['a']);
  expect(wrapper.emitted('update:modelValue')[0]).toEqual([['a', 'b']]);
  wrapper.findComponent(Dropdown).vm.$emit('select', options[0]);
  expect(wrapper.emitted('update:modelValue')[1]).toEqual([['b']]);
  expect(wrapper.emitted('update:modelValue')[0][0]).toEqual(['a', 'b']);
});
