import { createI18n } from 'vue-i18n';
import { mount } from '@vue/test-utils';
import en from 'dashboard/i18n/locale/en';
import PipelineBoard from '../PipelineBoard.vue';

const drag = vi.hoisted(() => ({ options: null }));
vi.mock('dashboard/composables/useDragDrop', () => ({
  useDragDrop: options => {
    drag.options = options;
  },
}));

const opportunity = {
  id: 51,
  contact: { id: 31, name: 'Ana Example' },
  stage: { id: 11, name: 'New', kind: 'open' },
  assignee: null,
  amount: null,
  source: 'manual',
};
const columns = [
  {
    id: 11,
    name: 'New',
    kind: 'open',
    count: 1,
    amountTotal: '0.00',
    opportunities: [opportunity],
  },
  {
    id: 12,
    name: 'Interested',
    kind: 'open',
    count: 0,
    amountTotal: '0.00',
    opportunities: [],
  },
];

const render = props =>
  mount(PipelineBoard, {
    props: { columns, ...props },
    global: {
      plugins: [createI18n({ legacy: false, locale: 'en', messages: { en } })],
      stubs: { Button: true, Avatar: true, StageBadge: true },
    },
  });

describe('PipelineBoard shared drag interaction', () => {
  it('emits a cross-stage move without mutating server columns and suppresses a drag click', async () => {
    const original = structuredClone(columns);
    const wrapper = render();
    drag.options.onDragStart({ opportunity });
    await wrapper
      .get('ul[data-stage-id="11"] [data-opportunity-open]')
      .trigger('click');
    expect(wrapper.emitted('open')).toBeUndefined();
    drag.options.onDrop({
      id: 51,
      data: { opportunity },
      fromGroup: 11,
      toGroup: 12,
    });
    expect(wrapper.emitted('drop')[0][0]).toEqual({
      opportunity,
      sourceStage: columns[0],
      targetStage: columns[1],
    });
    expect(columns).toEqual(original);
    drag.options.onDragEnd({ canceled: false });
    await wrapper.vm.$nextTick();
    await wrapper
      .get('ul[data-stage-id="12"] [data-opportunity-open]')
      .trigger('click');
    expect(wrapper.emitted('open')).toEqual([[51]]);
    wrapper.unmount();
  });

  it('opens a click without movement and keeps contextual actions separate', async () => {
    const wrapper = render();
    await wrapper
      .get('ul[data-stage-id="11"] [data-opportunity-open]')
      .trigger('click');
    expect(wrapper.emitted('open')).toEqual([[51]]);
    wrapper
      .findAllComponents({ name: 'OpportunityCard' })
      .at(-1)
      .vm.$emit('action', { action: 'move', stageId: 12, opportunity });
    expect(wrapper.emitted('action')[0][0]).toMatchObject({
      action: 'move',
      stageId: 12,
      opportunity,
    });
    expect(wrapper.emitted('open')).toHaveLength(1);
    wrapper.unmount();
  });

  it('highlights a destination and clears it on cancellation', async () => {
    const wrapper = render();
    drag.options.onDragStart({ opportunity });
    drag.options.onDragOver({ group: 12 });
    await wrapper.vm.$nextTick();
    expect(
      wrapper
        .get('ul[data-stage-id="12"]')
        .element.closest('section')
        .classList.contains('bg-n-alpha-1')
    ).toBe(true);
    drag.options.onDragEnd({ canceled: true });
    await wrapper.vm.$nextTick();
    expect(
      wrapper
        .get('ul[data-stage-id="12"]')
        .element.closest('section')
        .classList.contains('bg-n-alpha-1')
    ).toBe(false);
    expect(wrapper.emitted('drop')).toBeUndefined();
    wrapper.unmount();
  });

  it('opens the gap in the first slot with a short animation and no blue ring', async () => {
    const wrapper = render();
    expect(
      drag.options.dropPosition({
        source: { data: { opportunity } },
        group: 12,
      })
    ).toBe(0);
    expect(drag.options.animation).toBe(140);
    const classes = wrapper.get('li').classes().join(' ');
    expect(classes).not.toContain('blue');
    drag.options.onDragStart({ opportunity });
    drag.options.onDragOver({ group: 12 });
    await wrapper.vm.$nextTick();
    expect(
      wrapper
        .get('ul[data-stage-id="12"]')
        .element.closest('section')
        .className.includes('blue')
    ).toBe(false);
    wrapper.unmount();
  });

  it('puts the dropped card first in the destination, where the gap was shown', () => {
    const second = { ...opportunity, id: 52, contact: { id: 32, name: 'Bo' } };
    const wrapper = render({
      columns: [
        columns[0],
        { ...columns[1], count: 1, opportunities: [second] },
      ],
    });
    drag.options.onDrop({
      id: 51,
      data: { opportunity },
      fromGroup: 11,
      toGroup: 12,
    });
    return wrapper.vm.$nextTick().then(() => {
      expect(
        wrapper
          .findAll('ul[data-stage-id="12"] > li')
          .map(item => item.attributes('data-opportunity-id'))
      ).toEqual(['51', '52']);
      wrapper.unmount();
    });
  });

  it.each(['recent_movement', 'oldest_movement', 'amount_desc', 'amount_asc'])(
    'keeps the %s gap equal to the destination',
    async sortOrder => {
      const moving = { ...opportunity, amount: '50', movementAt: 1 };
      const other = [
        { ...opportunity, id: 61, amount: '100', movementAt: 10 },
        { ...opportunity, id: 62, amount: '0', movementAt: 20 },
        { ...opportunity, id: 63, amount: null, movementAt: 30 },
      ];
      const wrapper = render({
        sortOrder,
        columns: [
          { ...columns[0], opportunities: [moving] },
          { ...columns[1], count: 3, opportunities: other },
        ],
      });
      drag.options.onDragStart({ opportunity: moving });
      const gap = drag.options.dropPosition({
        source: { data: { opportunity: moving } },
        group: 12,
      });
      drag.options.onDrop({
        id: moving.id,
        data: { opportunity: moving },
        fromGroup: 11,
        toGroup: 12,
      });
      await wrapper.vm.$nextTick();
      const ids = wrapper
        .findAll('ul[data-stage-id="12"] > li')
        .map(item => Number(item.attributes('data-opportunity-id')));
      expect(ids.indexOf(moving.id)).toBe(gap);
      expect(gap).toBe(
        {
          recent_movement: 0,
          oldest_movement: 3,
          amount_desc: 1,
          amount_asc: 1,
        }[sortOrder]
      );
      wrapper.unmount();
    }
  );

  it('ignores same-stage and disabled moves', () => {
    const wrapper = render();
    drag.options.onDrop({
      id: 51,
      data: { opportunity },
      fromGroup: 11,
      toGroup: 11,
    });
    expect(wrapper.emitted('drop')).toBeUndefined();
    wrapper.unmount();
    const disabled = render({ disabled: true });
    expect(drag.options.disabled()).toBe(true);
    drag.options.onDrop({
      id: 51,
      data: { opportunity },
      fromGroup: 11,
      toGroup: 12,
    });
    expect(disabled.emitted('drop')).toBeUndefined();
    disabled.unmount();
  });

  it('requests a lost transition while leaving the card in its original column for confirmation', async () => {
    const lost = { ...columns[1], kind: 'lost' };
    const wrapper = render({ columns: [columns[0], lost] });
    drag.options.onDrop({
      id: 51,
      data: { opportunity },
      fromGroup: 11,
      toGroup: 12,
    });
    await wrapper.vm.$nextTick();
    expect(wrapper.emitted('drop')[0][0].targetStage.kind).toBe('lost');
    expect(
      wrapper.get('ul[data-stage-id="11"] [data-opportunity-id="51"]').exists()
    ).toBe(true);
    wrapper.unmount();
  });
});
