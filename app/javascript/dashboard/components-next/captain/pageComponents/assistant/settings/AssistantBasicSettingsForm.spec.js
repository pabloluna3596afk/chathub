import { flushPromises, shallowMount } from '@vue/test-utils';
import Avatar from 'dashboard/components-next/avatar/Avatar.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import Input from 'dashboard/components-next/input/Input.vue';
import AssistantBasicSettingsForm from './AssistantBasicSettingsForm.vue';

const policy = vi.hoisted(() => ({ enabled: true }));
vi.mock('dashboard/composables/usePolicy', () => ({
  usePolicy: () => ({ isFeatureFlagEnabled: () => policy.enabled }),
}));
vi.mock('vue-i18n', () => ({ useI18n: () => ({ t: key => key }) }));

describe('Assistant document auto-sync preference', () => {
  beforeEach(() => {
    policy.enabled = true;
  });

  it('preserves a disabled preference while editing the assistant name', async () => {
    const wrapper = shallowMount(AssistantBasicSettingsForm, {
      props: {
        assistant: {
          name: 'Asistente',
          description: 'Atención al cliente',
          config: {
            product_name: 'Casa Cacao',
            feature_document_auto_sync: false,
          },
        },
      },
    });
    wrapper
      .findAllComponents(Input)[0]
      .vm.$emit('update:modelValue', 'Otro nombre');
    wrapper.findComponent(Button).vm.$emit('click');
    await flushPromises();

    expect(wrapper.emitted('submit')[0][0]).toMatchObject({
      name: 'Otro nombre',
      config: { feature_document_auto_sync: false },
    });
  });

  it('lets an eligible assistant without an existing setting turn auto-sync off', async () => {
    const wrapper = shallowMount(AssistantBasicSettingsForm, {
      props: {
        assistant: {
          name: 'Asistente',
          description: 'Atención al cliente',
          config: { product_name: 'Casa Cacao' },
        },
      },
    });
    const checkbox = wrapper.findAll('input[type="checkbox"]').at(-1);
    expect(checkbox.element.checked).toBe(true);
    await checkbox.setValue(false);
    wrapper.findComponent(Button).vm.$emit('click');
    await flushPromises();

    expect(
      wrapper.emitted('submit')[0][0].config.feature_document_auto_sync
    ).toBe(false);
  });

  it('does not offer auto-sync when the account feature is unavailable', () => {
    policy.enabled = false;
    const wrapper = shallowMount(AssistantBasicSettingsForm);

    expect(wrapper.findAll('input[type="checkbox"]')).toHaveLength(4);
  });
});

const assistant = {
  name: 'Sofia',
  description: 'Support assistant',
  avatar_url: 'https://cdn.example.com/sofia.png',
  config: { product_name: 'ChatHub' },
};

const mountComponent = () =>
  shallowMount(AssistantBasicSettingsForm, { props: { assistant } });

describe('AssistantBasicSettingsForm avatar', () => {
  beforeEach(() => {
    policy.enabled = true;
  });

  it('gives feature checkboxes a 44 px touch target below md', () => {
    const labels = mountComponent()
      .findAll('label')
      .filter(label => label.classes().includes('max-md:min-h-11'));

    expect(labels).toHaveLength(5);
  });

  it('shows the assistant photo with the upload control enabled', () => {
    const avatar = mountComponent().findComponent(Avatar);

    expect(avatar.props('src')).toBe('https://cdn.example.com/sofia.png');
    expect(avatar.props('name')).toBe('Sofia');
    expect(avatar.props('allowUpload')).toBe(true);
  });

  it('emits the selected file when a photo is uploaded', () => {
    const wrapper = mountComponent();
    const payload = { file: new File(['x'], 'sofia.png'), url: 'blob:x' };

    wrapper.findComponent(Avatar).vm.$emit('upload', payload);

    expect(wrapper.emitted('uploadAvatar')[0]).toEqual([payload]);
  });

  it('emits deleteAvatar when the photo is removed', () => {
    const wrapper = mountComponent();

    wrapper.findComponent(Avatar).vm.$emit('delete');

    expect(wrapper.emitted('deleteAvatar')).toHaveLength(1);
  });
});
