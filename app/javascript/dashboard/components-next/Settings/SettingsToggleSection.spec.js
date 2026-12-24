import { mount } from '@vue/test-utils';
import { createI18n } from 'vue-i18n';
import SettingsToggleSection from './SettingsToggleSection.vue';

describe('settings switch accessible name', () => {
  it.each(['Enable business hours', 'Habilitar el formulario previo'])(
    'names the switch from its visible heading: %s',
    header => {
      const wrapper = mount(SettingsToggleSection, {
        props: { header },
        global: {
          plugins: [
            createI18n({
              legacy: false,
              locale: 'en',
              messages: { en: { SWITCH: { TOGGLE: 'Toggle' } } },
            }),
          ],
          stubs: {
            AssistantNameText: {
              props: ['text'],
              template: '<span>{{ text }}</span>',
            },
          },
        },
      });
      expect(wrapper.get('[role=switch]').attributes('aria-label')).toBe(
        header
      );
      expect(wrapper.get('[role=switch]').attributes('aria-checked')).toBe(
        'false'
      );
    }
  );
});
