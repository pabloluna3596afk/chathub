import { mount } from '@vue/test-utils';
import { createI18n } from 'vue-i18n';
import en from 'dashboard/i18n/locale/en/report.json';
import Editor from '../components/CalculationEditor.vue';
import PanelSelect from '../components/PanelSelect.vue';
import MenuPopover from 'dashboard/components-next/dropdown-menu/MenuPopover.vue';
import DropdownMenu from 'dashboard/components-next/dropdown-menu/DropdownMenu.vue';

const catalog = {
  operators: ['add', 'subtract', 'multiply', 'divide'],
  attributes: [
    {
      id: '1',
      label: 'Importe',
      type: 'currency',
      unit: 'USD',
      entity: 'conversation',
    },
    {
      id: '2',
      label: 'Descuento',
      type: 'currency',
      unit: 'USD',
      entity: 'conversation',
    },
  ],
  metrics: {
    confirmed_count: 'appointments',
    appointments_count: 'appointments',
  },
};
const emptyDefinition = {
  id: 'new-field',
  name: '',
  scope: 'record',
  expression: { operator: 'subtract', left: {}, right: {} },
};
const mountEditor = (definitions, definition = emptyDefinition) =>
  mount(Editor, {
    props: { catalog, definitions, definition },
    global: {
      plugins: [createI18n({ legacy: false, locale: 'en', messages: { en } })],
      stubs: { Dialog: true, Icon: true, Teleport: true },
    },
  });

describe('calculation editor', () => {
  it('creates a record calculation through the controls and shows its resulting currency', async () => {
    const wrapper = mountEditor([]);
    await wrapper.find('input').setValue('Neto');
    const choices = wrapper.findAllComponents(PanelSelect);
    await choices[0].get('button').trigger('click');
    expect(choices[0].getComponent(MenuPopover).props('chatMenu')).toBe(true);
    await choices[0]
      .getComponent(DropdownMenu)
      .findAll('button')[0]
      .trigger('click');
    await choices[2].get('button').trigger('click');
    await choices[2]
      .getComponent(DropdownMenu)
      .findAll('button')[1]
      .trigger('click');
    expect(wrapper.text()).toContain('USD');
    await wrapper.find('form').trigger('submit');
    expect(wrapper.emitted('update:definitions')[0][0][0]).toMatchObject({
      name: 'Neto',
      scope: 'record',
      expression: {
        operator: 'subtract',
        left: { attribute_id: '1' },
        right: { attribute_id: '2' },
      },
    });
  });
  it('keeps invalid drafts open and shows a clear validation message', async () => {
    const wrapper = mountEditor([]);
    await wrapper.find('form').trigger('submit');
    expect(wrapper.find('[role="alert"]').text()).toContain(
      'Escribe un nombre'
    );
    expect(wrapper.emitted('update:definitions')).toBeUndefined();
  });
  it('edits a saved metric without changing its identity', async () => {
    const definition = {
      id: 'ratio',
      name: 'Confirmadas',
      scope: 'metric',
      expression: {
        operator: 'divide',
        left: { metric: 'confirmed_count' },
        right: { metric: 'appointments_count' },
      },
    };
    const wrapper = mountEditor([definition], definition);
    expect(
      wrapper
        .findAll('button')
        .filter(button => button.attributes('type') !== 'button')
    ).toHaveLength(1);
    await wrapper.find('input').setValue('Proporción confirmada');
    await wrapper.find('form').trigger('submit');
    expect(wrapper.emitted('saved')[0][0].id).toBe('ratio');
    expect(wrapper.emitted('close')).toBeUndefined();
    expect(wrapper.emitted('update:definitions')[0][0][0]).toMatchObject({
      id: 'ratio',
      name: 'Proporción confirmada',
    });
  });
});
