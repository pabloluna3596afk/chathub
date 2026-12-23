import { createStore } from 'vuex';
import { mount, flushPromises } from '@vue/test-utils';
import DropdownContainer from '../DropdownContainer.vue';
import DropdownBody from '../DropdownBody.vue';
import DropdownItem from '../DropdownItem.vue';
import { provideDropdownTeleport } from '../provider';

it('MENU-03 closes a teleported dropdown from its options and focuses its wrapped trigger', async () => {
  const parentKey = vi.fn();
  document.body.addEventListener('keydown', parentKey);
  const wrapper = mount(
    {
      components: { DropdownContainer, DropdownBody, DropdownItem },
      setup() {
        provideDropdownTeleport();
        return { action: vi.fn() };
      },
      template: `<DropdownContainer><template #trigger="{toggle}"><div><button @click="toggle">Open</button></div></template><DropdownBody><DropdownItem label="Option" :click="action"/></DropdownBody></DropdownContainer>`,
    },
    {
      attachTo: document.body,
      global: {
        plugins: [createStore({ getters: { 'accounts/isRTL': () => false } })],
      },
    }
  );
  try {
    const trigger = wrapper.get('button');
    await trigger.trigger('click');
    await flushPromises();
    const option = document.querySelector('[data-dropdown-menu] button');
    option.focus();
    option.dispatchEvent(
      new KeyboardEvent('keydown', {
        key: 'Escape',
        bubbles: true,
        cancelable: true,
      })
    );
    await flushPromises();
    expect(document.querySelector('[data-dropdown-menu]')).toBeNull();
    expect(document.activeElement).toBe(trigger.element);
    expect(parentKey).not.toHaveBeenCalled();
  } finally {
    wrapper.unmount();
    document.body.removeEventListener('keydown', parentKey);
  }
});

it('MENU-03 lets the innermost dropdown consume Escape', async () => {
  const wrapper = mount(
    {
      components: { DropdownContainer, DropdownBody, DropdownItem },
      setup: () => ({ action: vi.fn() }),
      template: `<DropdownContainer><template #trigger="{toggle}"><button @click="toggle">Outer</button></template><DropdownBody><DropdownContainer><template #trigger="{toggle}"><button @click="toggle">Inner</button></template><DropdownBody><DropdownItem label="Nested" :click="action"/></DropdownBody></DropdownContainer></DropdownBody></DropdownContainer>`,
    },
    {
      attachTo: document.body,
      global: {
        plugins: [createStore({ getters: { 'accounts/isRTL': () => false } })],
      },
    }
  );
  try {
    await wrapper.get('button').trigger('click');
    await wrapper
      .findAll('button')
      .find(button => button.text() === 'Inner')
      .trigger('click');
    const menus = wrapper.findAllComponents(DropdownContainer);
    await menus[1]
      .getComponent(DropdownItem)
      .get('button')
      .trigger('keydown', { key: 'Escape' });
    await flushPromises();
    expect(menus[1].findComponent(DropdownBody).exists()).toBe(false);
    expect(menus[0].findComponent(DropdownBody).exists()).toBe(true);
  } finally {
    wrapper.unmount();
  }
});
