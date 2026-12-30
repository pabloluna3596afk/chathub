import { config, shallowMount } from '@vue/test-utils';
import { createI18n } from 'vue-i18n';
import FloatingVue from 'floating-vue';
import TaskKanbanCard from '../TaskKanbanCard.vue';
import Avatar from 'next/avatar/Avatar.vue';
import TeamIcon from 'next/TeamIcon.vue';
import en from 'dashboard/i18n/locale/en/internalTasks.json';
import es from 'dashboard/i18n/locale/es/internalTasks.json';

const i18n = createI18n({ legacy: false, locale: 'es', messages: { en, es } });
config.global.plugins = [i18n, FloatingVue];

const { push } = vi.hoisted(() => ({ push: vi.fn() }));
vi.mock('vue-router', () => ({
  useRoute: () => ({
    params: { accountId: 1 },
    query: { view: 'board', tab: 'team' },
  }),
  useRouter: () => ({ push }),
}));

const task = {
  id: 42,
  title: 'Review insurance authorization',
  status: 'pending',
  priority: 'high',
  dueAt: Date.parse('2026-12-25T16:00:00Z') / 1000,
  createdAt: Date.parse('2026-12-28T15:51:00Z') / 1000,
  conversation: { contactName: 'Ana Perez', thumbnail: '/contact.png' },
  assignedTo: { id: 3, name: 'Carolina', thumbnail: '/agent.png' },
  team: { id: 7, name: 'Reception' },
};
const mountCard = (overrides = {}, locale = 'es') => {
  i18n.global.locale.value = locale;
  return shallowMount(TaskKanbanCard, {
    props: { task: { ...task, ...overrides } },
    global: {
      stubs: { TaskPriority: false },
      config: {
        globalProperties: {
          $store: {
            getters: { 'internalTasks/getTimezone': 'America/Guayaquil' },
          },
        },
      },
    },
  });
};

describe('TaskKanbanCard', () => {
  beforeEach(() => {
    vi.useFakeTimers();
    vi.setSystemTime(new Date('2026-12-28T16:00:00Z'));
  });
  afterEach(() => vi.useRealTimers());

  it('shows an overdue deadline alongside priority, without creation time', () => {
    const wrapper = mountCard();
    expect(wrapper.text()).toContain('hace 3 días');
    expect(wrapper.text()).toContain('Alta');
    expect(wrapper.text()).not.toContain('9 minutos');
    expect(wrapper.get('.text-n-ruby-11').text()).toBe('hace 3 días');
    expect(wrapper.find('.uppercase').exists()).toBe(false);
  });

  it('uses the account timezone and locale for upcoming deadlines', () => {
    const wrapper = mountCard(
      { dueAt: Date.parse('2026-12-29T15:30:00Z') / 1000 },
      'en'
    );
    expect(wrapper.text()).toContain('Tomorrow, 10:30');
    expect(wrapper.text()).toContain('High');
    expect(wrapper.find('.text-n-ruby-11').exists()).toBe(false);
  });

  it('does not mark completed tasks overdue', () => {
    const wrapper = mountCard({ status: 'completed' });
    expect(wrapper.find('.text-n-ruby-11').exists()).toBe(false);
  });

  it('hides normal priority and an absent deadline', () => {
    const wrapper = mountCard({ priority: 'normal', dueAt: null });
    expect(wrapper.text()).not.toContain('Normal');
    expect(wrapper.text()).not.toContain('Añadir fecha');
    expect(wrapper.find('.text-n-ruby-11').exists()).toBe(false);
  });

  it('shows the contact photo and prefers the person over the team', () => {
    const avatars = mountCard().findAllComponents(Avatar);
    expect(avatars.map(avatar => avatar.props('name'))).toEqual([
      'Carolina',
      'Ana Perez',
    ]);
    expect(avatars.map(avatar => avatar.props('src'))).toEqual([
      '/agent.png',
      '/contact.png',
    ]);
    expect(avatars.every(avatar => avatar.props('roundedFull'))).toBe(true);
  });

  it('shows the shared team icon without inventing an empty assignee', () => {
    const wrapper = mountCard({ assignedTo: null });
    expect(wrapper.findComponent(TeamIcon).props('team')).toEqual(task.team);
    expect(
      mountCard({ assignedTo: null, team: null }).findAllComponents(Avatar)
    ).toHaveLength(1);
  });

  it('opens the existing task detail', async () => {
    await mountCard().get('button').trigger('click');
    expect(push).toHaveBeenCalledWith({
      path: '/app/accounts/1/tasks/42',
      query: { view: 'board', tab: 'team' },
    });
  });
});
