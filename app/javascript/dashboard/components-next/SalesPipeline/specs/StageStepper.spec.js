import { mount } from '@vue/test-utils';
import StageStepper from '../StageStepper.vue';

const stages = [
  { id: 1, name: 'New', kind: 'open' },
  { id: 2, name: 'Interested', kind: 'open' },
  {
    id: 3,
    name: 'A very long stage name that must stay inside the scroll region',
    kind: 'open',
  },
  { id: 4, name: 'Won', kind: 'won' },
];
describe('StageStepper', () => {
  it('renders previous/current/next with accessible state and complete titles', async () => {
    const wrapper = mount(StageStepper, {
      props: { stages, stageId: 2 },
      global: { mocks: { $t: key => key } },
    });
    const buttons = wrapper.findAll('[role="radio"]');
    expect(buttons).toHaveLength(3);
    expect(buttons[0].get('span').classes()).toContain('bg-n-blue-9');
    expect(buttons[1].attributes('aria-checked')).toBe('true');
    expect(buttons[1].attributes('tabindex')).toBe('0');
    expect(buttons[2].attributes('aria-label')).toBe(stages[2].name);
    expect(wrapper.get('[role="radiogroup"]').classes()).toContain('min-w-0');
    await buttons[0].trigger('click');
    expect(wrapper.emitted('move')).toEqual([[1]]);
  });
  it('moves and focuses with arrows, wraps, and supports Home and End', async () => {
    const wrapper = mount(StageStepper, {
      attachTo: document.body,
      props: { stages, stageId: 2 },
      global: { mocks: { $t: key => key } },
    });
    const buttons = wrapper.findAll('button');
    await buttons[1].trigger('keydown', { key: 'ArrowRight' });
    expect(document.activeElement).toBe(buttons[2].element);
    await buttons[2].trigger('keydown', { key: 'ArrowRight' });
    await buttons[0].trigger('keydown', { key: 'ArrowLeft' });
    await buttons[2].trigger('keydown', { key: 'Home' });
    await buttons[0].trigger('keydown', { key: 'End' });
    expect(wrapper.emitted('move')).toEqual([[3], [1], [3], [1], [3]]);
    wrapper.unmount();
  });
  it('blocks keyboard transitions while a request is pending', async () => {
    const wrapper = mount(StageStepper, {
      props: { stages, stageId: 2, disabled: true },
    });
    await wrapper
      .findAll('button')[1]
      .trigger('keydown', { key: 'ArrowRight' });
    expect(wrapper.emitted('move')).toBeUndefined();
  });
});

it('requests the existing won confirmation from the final segment', async () => {
  const wrapper = mount(StageStepper, {
    props: { stages, stageId: 2, includeWon: true },
  });
  await wrapper.findAll('button').at(-1).trigger('click');
  expect(wrapper.emitted('win')).toHaveLength(1);
  expect(wrapper.emitted('move')).toBeUndefined();
});
