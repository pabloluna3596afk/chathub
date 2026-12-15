import { mount } from '@vue/test-utils';
import { createI18n } from 'vue-i18n';
import en from 'dashboard/i18n/locale/en/report.json';
import Editor from '../components/CalculationEditor.vue';
import BlockChoices from '../components/BlockChoices.vue';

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
const mountEditor = definitions =>
  mount(Editor, {
    props: { catalog, definitions },
    global: {
      plugins: [createI18n({ legacy: false, locale: 'en', messages: { en } })],
      stubs: { Dialog: true, Icon: true },
    },
  });

describe('calculation editor', () => {
  it('creates a record calculation through the controls and shows its resulting currency', async () => {
    const wrapper = mountEditor([]);
    await wrapper
      .findAll('button')
      .find(button => button.text().includes('Crear campo'))
      .trigger('click');
    await wrapper.find('input').setValue('Neto');
    const choices = wrapper.findAllComponents(BlockChoices);
    await choices[0].findAll('button')[0].trigger('click');
    await choices[2].findAll('button')[1].trigger('click');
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
    await wrapper.findAll('button')[0].trigger('click');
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
    const wrapper = mountEditor([definition]);
    await wrapper
      .find('[aria-label="Editar cálculo: Confirmadas"]')
      .trigger('click');
    await wrapper.find('input').setValue('Proporción confirmada');
    await wrapper.find('form').trigger('submit');
    expect(wrapper.emitted('update:definitions')[0][0][0]).toMatchObject({
      id: 'ratio',
      name: 'Proporción confirmada',
    });
  });
});
