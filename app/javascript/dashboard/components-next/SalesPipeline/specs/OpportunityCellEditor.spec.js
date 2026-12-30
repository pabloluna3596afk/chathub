import { mount, flushPromises } from '@vue/test-utils';
import { createStore } from 'vuex';
import { createI18n } from 'vue-i18n';
import OpportunityCellEditor from '../OpportunityCellEditor.vue';
import MenuPopover from 'dashboard/components-next/dropdown-menu/MenuPopover.vue';
import en from 'dashboard/i18n/locale/en';

const row = {
  id: 8,
  status: 'open',
  amount: '20.00',
  assignee: null,
  stage: { id: 1 },
};
const stages = [
  { id: 1, name: 'New', kind: 'open' },
  { id: 2, name: 'Quote', kind: 'open' },
  { id: 3, name: 'Won', kind: 'won' },
  { id: 4, name: 'Lost', kind: 'lost' },
];
const render = (field, overrides = {}) =>
  mount(OpportunityCellEditor, {
    props: { row, stages, field, label: 'Edit sale', ...overrides },
    slots: { default: '20.00' },
    attachTo: document.body,
    global: {
      plugins: [
        createI18n({ legacy: false, locale: 'en', messages: { en } }),
        createStore({
          getters: { 'agents/getAgents': () => [{ id: 9, name: 'Agent' }] },
        }),
      ],
      stubs: {
        MenuPopover: {
          template: '<div><slot name="trigger" :toggle="() => {}" /></div>',
        },
      },
    },
  });

describe('inline opportunity cells', () => {
  it('keeps focus while a save is pending and blocks a second edit', async () => {
    const wrapper = render('amount', {
      onSave: () => wrapper.setProps({ disabled: true }),
    });
    await wrapper.get('button').trigger('click');
    await wrapper.get('input').setValue('25');
    await wrapper.get('input').trigger('keydown', { key: 'Enter' });
    await flushPromises();
    expect(document.activeElement).toBe(wrapper.get('button').element);
    await wrapper.get('button').trigger('click');
    expect(wrapper.find('input').exists()).toBe(false);
    expect(wrapper.emitted('save')).toHaveLength(1);
    wrapper.unmount();
  });
  it.each(['Enter', 'blur'])(
    'saves a parsed amount once on %s and restores keyboard focus',
    async key => {
      const wrapper = render('amount');
      await wrapper.get('button').trigger('click');
      await wrapper.get('input').setValue('35,50');
      if (key === 'blur') await wrapper.get('input').trigger('blur');
      else await wrapper.get('input').trigger('keydown', { key });
      await flushPromises();
      expect(wrapper.emitted('save')).toEqual([
        [{ opportunity: row, payload: { amount: 35.5 } }],
      ]);
      if (key === 'Enter')
        expect(document.activeElement).toBe(wrapper.get('button').element);
      wrapper.unmount();
    }
  );
  it('cancels with Escape without a request and keeps invalid amounts editable', async () => {
    const wrapper = render('amount');
    await wrapper.get('button').trigger('click');
    await wrapper.get('input').setValue('-2');
    await wrapper.get('input').trigger('keydown', { key: 'Enter' });
    expect(wrapper.find('input').exists()).toBe(true);
    expect(wrapper.emitted('save')).toBeUndefined();
    await wrapper.get('input').trigger('keydown', { key: 'Escape' });
    expect(wrapper.find('input').exists()).toBe(false);
    expect(wrapper.emitted('save')).toBeUndefined();
    wrapper.unmount();
  });
  it('moves open stages but delegates terminal states to the existing dialogs', async () => {
    const wrapper = render('stage');
    const menu = wrapper.findComponent(MenuPopover);
    menu.vm.$emit('action', { value: 2, stage: stages[1] });
    menu.vm.$emit('action', { value: 3, stage: stages[2] });
    menu.vm.$emit('action', { value: 4, stage: stages[3] });
    expect(wrapper.emitted('save')[0][0]).toMatchObject({
      action: 'move',
      payload: { pipeline_stage_id: 2 },
    });
    expect(wrapper.emitted('action').map(([item]) => item.action)).toEqual([
      'win',
      'lose',
    ]);
    wrapper.unmount();
  });
  it('reopens a closed sale through the existing reopen action', () => {
    const wrapper = render('stage', {
      row: { ...row, status: 'won', stage: stages[2] },
    });
    wrapper
      .findComponent(MenuPopover)
      .vm.$emit('action', { value: 2, stage: stages[1] });
    expect(wrapper.emitted('save')[0][0].action).toBe('reopen');
    wrapper.unmount();
  });
  it('assigns and unassigns without opening the detail panel', () => {
    const wrapper = render('owner');
    wrapper.findComponent(MenuPopover).vm.$emit('action', { value: 9 });
    expect(wrapper.emitted('save')[0][0].payload).toEqual({ assignee_id: 9 });
    wrapper.unmount();
  });
});
