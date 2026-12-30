import { shallowMount, flushPromises } from '@vue/test-utils';
import CitasAssistantSettings from '../CitasAssistantSettings.vue';
import AssistantAPI from 'dashboard/api/captain/assistant';
import CaptainInboxesAPI from 'dashboard/api/captain/inboxes';

const { dispatch, onSaved } = vi.hoisted(() => ({
  dispatch: vi.fn(),
  onSaved: vi.fn(),
}));
vi.mock('vue-router', () => ({ useRoute: () => ({ query: {} }) }));
vi.mock('dashboard/composables/store', () => ({
  useStore: () => ({ dispatch }),
}));
vi.mock('dashboard/api/captain/assistant', () => ({
  default: { show: vi.fn() },
}));
vi.mock('dashboard/api/captain/inboxes', () => ({
  default: { updateAppointments: vi.fn() },
}));

const mountPage = async () => {
  const wrapper = shallowMount(CitasAssistantSettings, {
    props: { assistants: [{ id: 3, name: 'Agenda' }] },
  });
  await flushPromises();
  return wrapper;
};
const submit = wrapper =>
  wrapper
    .findComponent({ name: 'AssistantAppointmentsForm' })
    .vm.$emit('submit', {
      config: { appointments: { enabled: true } },
      inboxChanges: [{ inboxId: 10, appointmentsEnabled: false }],
      onSaved,
    });

describe('appointment inbox permissions in their single settings owner', () => {
  beforeEach(() => {
    vi.clearAllMocks();
    AssistantAPI.show.mockResolvedValue({ data: { id: 3, name: 'Agenda' } });
    dispatch.mockResolvedValue({
      id: 3,
      config: { appointments: { enabled: true } },
    });
    CaptainInboxesAPI.updateAppointments.mockResolvedValue({});
  });

  it('saves configuration before inbox permissions and updates the discard baseline after success', async () => {
    const wrapper = await mountPage();
    submit(wrapper);
    await flushPromises();
    expect(dispatch).toHaveBeenCalledWith('captainAssistants/update', {
      id: 3,
      config: { appointments: { enabled: true } },
    });
    expect(CaptainInboxesAPI.updateAppointments).toHaveBeenCalledWith({
      assistantId: 3,
      inboxId: 10,
      appointmentsEnabled: false,
    });
    expect(dispatch.mock.invocationCallOrder[0]).toBeLessThan(
      CaptainInboxesAPI.updateAppointments.mock.invocationCallOrder[0]
    );
    expect(onSaved).toHaveBeenCalledOnce();
    expect(
      wrapper
        .findComponent({ name: 'AssistantAppointmentsForm' })
        .props('assistant').config.appointments.enabled
    ).toBe(true);
  });

  it('selects the only assistant when the asynchronous catalog arrives after mounting', async () => {
    const wrapper = shallowMount(CitasAssistantSettings, {
      props: { assistants: [] },
    });
    await wrapper.setProps({ assistants: [{ id: 3, name: 'Agenda' }] });
    await flushPromises();
    expect(AssistantAPI.show).toHaveBeenCalledWith(3);
    expect(
      wrapper.findComponent({ name: 'AssistantAppointmentsForm' }).exists()
    ).toBe(true);
  });

  it('keeps the newest assistant when an earlier request resolves later', async () => {
    let finishOld;
    AssistantAPI.show.mockReturnValueOnce(
      new Promise(resolve => {
        finishOld = resolve;
      })
    );
    AssistantAPI.show.mockResolvedValueOnce({
      data: { id: 4, name: 'Second' },
    });
    const wrapper = await mountPage();
    wrapper
      .findComponent({ name: 'ComboBox' })
      .vm.$emit('update:modelValue', 4);
    await flushPromises();
    finishOld({ data: { id: 3, name: 'Old' } });
    await flushPromises();
    expect(
      wrapper
        .findComponent({ name: 'AssistantAppointmentsForm' })
        .props('assistant').id
    ).toBe(4);
  });

  it('keeps permissions untouched when configuration fails', async () => {
    dispatch.mockRejectedValue(new Error('network'));
    const wrapper = await mountPage();
    submit(wrapper);
    await flushPromises();
    expect(CaptainInboxesAPI.updateAppointments).not.toHaveBeenCalled();
    expect(onSaved).not.toHaveBeenCalled();
    expect(wrapper.find('[role="alert"]').exists()).toBe(true);
  });

  it('keeps the draft and old baseline when an inbox request fails', async () => {
    CaptainInboxesAPI.updateAppointments.mockRejectedValue(
      new Error('network')
    );
    const wrapper = await mountPage();
    submit(wrapper);
    await flushPromises();
    expect(onSaved).not.toHaveBeenCalled();
    expect(
      wrapper
        .findComponent({ name: 'AssistantAppointmentsForm' })
        .props('assistant').config
    ).toBeUndefined();
    expect(wrapper.find('[role="alert"]').exists()).toBe(true);
  });
});
