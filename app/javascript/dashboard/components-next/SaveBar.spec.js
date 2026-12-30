import { mount } from '@vue/test-utils';
import SaveBar from './SaveBar.vue';
import UnsavedChangesGuard from './UnsavedChangesGuard.vue';

describe('SaveBar', () => {
  let wrapper;

  beforeEach(() => {
    wrapper = mount(SaveBar, {
      global: { stubs: { UnsavedChangesGuard: true } },
    });
  });

  afterEach(() => wrapper.unmount());

  it('appears only while dirty and keeps the navigation guard in sync', async () => {
    expect(wrapper.find('[data-save-bar]').exists()).toBe(false);
    await wrapper.setProps({ hasChanges: true });
    expect(wrapper.find('[data-save-bar]').exists()).toBe(true);
    expect(
      wrapper.getComponent(UnsavedChangesGuard).props('hasUnsavedChanges')
    ).toBe(true);
    await wrapper.setProps({ hasChanges: false });
    expect(wrapper.find('[data-save-bar]').exists()).toBe(false);
    expect(
      wrapper.getComponent(UnsavedChangesGuard).props('hasUnsavedChanges')
    ).toBe(false);
  });

  it('emits save and discard without owning persistence', async () => {
    await wrapper.setProps({ hasChanges: true });
    const buttons = wrapper.findAll('button');
    await buttons[0].trigger('click');
    await buttons[1].trigger('click');
    expect(wrapper.emitted('discard')).toHaveLength(1);
    expect(wrapper.emitted('save')).toHaveLength(1);
  });

  it('announces saving and disables both actions while the request is pending', async () => {
    await wrapper.setProps({ hasChanges: true, saving: true });
    expect(wrapper.get('[data-save-bar]').attributes('aria-busy')).toBe('true');
    expect(wrapper.get('[role="status"]').text()).toBe(
      'GENERAL.SAVE_STATE.SAVING'
    );
    const buttons = wrapper.findAll('button');
    buttons.forEach(button =>
      expect(button.attributes('disabled')).toBeDefined()
    );
    await buttons[0].trigger('click');
    await buttons[1].trigger('click');
    expect(wrapper.emitted('save')).toBeUndefined();
    expect(wrapper.emitted('discard')).toBeUndefined();
  });

  it('retains an accessible error and allows the same save action to retry', async () => {
    await wrapper.setProps({
      hasChanges: true,
      error: 'Unable to save profile',
    });
    expect(wrapper.get('[role="alert"]').text()).toBe('Unable to save profile');
    await wrapper.findAll('button')[1].trigger('click');
    expect(wrapper.emitted('save')).toHaveLength(1);
    expect(wrapper.find('[data-save-bar]').exists()).toBe(true);
    await wrapper.setProps({ error: '', saving: true });
    expect(wrapper.find('[role="alert"]').exists()).toBe(false);
  });
});
