import { shallowMount } from '@vue/test-utils';
import TaskActivityLog from '../TaskActivityLog.vue';
import Button from 'next/button/Button.vue';
import { createI18n } from 'vue-i18n';
import VueDOMPurifyHTML from 'vue-dompurify-html';
import en from 'dashboard/i18n/locale/en/internalTasks.json';
import es from 'dashboard/i18n/locale/es/internalTasks.json';

describe('task activity history', () => {
  it('explains saved changes in account time, resolves assignment names and keeps old records generic', async () => {
    const wrapper = shallowMount(TaskActivityLog, {
      props: {
        taskId: 1,
        events: [
          {
            id: 5,
            eventType: 'details_updated',
            createdAt: 1700000000,
            metadata: {
              changes: {
                title: ['Antes', 'Después'],
                description: ['Uno', 'Dos'],
                priority: ['high', 'urgent'],
                dueAt: ['2026-12-28T15:30:00Z', '2026-12-29T16:45:00Z'],
              },
            },
          },
          {
            id: 4,
            eventType: 'assigned',
            createdAt: 1700000000,
            user: { name: 'Actor' },
            metadata: { fromName: 'Ana', toName: 'Luis' },
          },
          {
            id: 3,
            eventType: 'team_changed',
            createdAt: 1700000000,
            metadata: { fromName: 'Citas', toName: 'Recepción' },
          },
          {
            id: 2,
            eventType: 'status_changed',
            createdAt: 1700000000,
            metadata: { from: 'pending', to: 'in_progress' },
          },
          {
            id: 1,
            eventType: 'assigned',
            createdAt: 1700000000,
            metadata: { from: 99, to: 101 },
          },
        ],
      },
      global: {
        plugins: [
          VueDOMPurifyHTML,
          createI18n({ legacy: false, locale: 'es', messages: { en, es } }),
        ],
        config: {
          globalProperties: {
            $store: {
              getters: {
                'internalTasks/getUIFlags': {},
                'internalTasks/getTimezone': 'America/Guayaquil',
              },
            },
          },
        },
      },
    });
    await wrapper.get('button').trigger('click');
    expect(wrapper.text()).toContain('Antes → Después');
    expect(wrapper.text()).toContain('Uno → Dos');
    expect(wrapper.text()).toContain('Alta → Urgente');
    expect(wrapper.text()).toContain('10:30');
    expect(wrapper.text()).toContain('11:45');
    expect(wrapper.text()).toContain('Ana → Luis');
    expect(wrapper.text()).toContain('Citas → Recepción');
    expect(wrapper.text()).toContain('Pendiente → En progreso');
    expect(wrapper.findAll('b.nm').map(node => node.text())).toEqual([
      'Actor',
      'Ana',
      'Luis',
    ]);
    const paragraphs = wrapper.findAll('section').at(-1).findAll('p');
    expect(paragraphs).toHaveLength(5);
    expect(paragraphs[3].text()).toMatch(
      /^Sistema cambió el estado: Pendiente → En progreso · /i
    );
    expect(wrapper.text()).not.toContain('99 → 101');
    wrapper.unmount();
  });
  it('starts collapsed, shows five recent changes and resets for another task without hiding notes', async () => {
    const events = Array.from({ length: 7 }, (_, index) => ({
      id: index + 1,
      eventType: 'created',
      createdAt: 1700000000 + index,
      user: { name: `Agent ${index + 1}` },
      metadata: {},
    }));
    events.push({
      id: 8,
      eventType: 'comment',
      createdAt: 1700000010,
      metadata: { comment: 'Keep this note' },
    });
    const wrapper = shallowMount(TaskActivityLog, {
      props: { taskId: 1, events },
      global: {
        plugins: [VueDOMPurifyHTML],
        config: {
          globalProperties: {
            $store: { getters: { 'internalTasks/getUIFlags': {} } },
          },
        },
      },
    });
    expect(wrapper.findAll('section').at(-1).findAll('p')).toHaveLength(0);
    expect(wrapper.get('button').attributes('aria-expanded')).toBe('false');
    expect(wrapper.text()).toContain('Keep this note');
    await wrapper.get('button').trigger('click');
    expect(wrapper.findAll('section').at(-1).findAll('p')).toHaveLength(5);
    await wrapper.findComponent(Button).vm.$emit('click');
    expect(wrapper.findAll('section').at(-1).findAll('p')).toHaveLength(7);
    await wrapper.setProps({ taskId: 2 });
    expect(wrapper.findAll('section').at(-1).findAll('p')).toHaveLength(0);
    expect(events).toHaveLength(8);
    wrapper.unmount();
  });
});
