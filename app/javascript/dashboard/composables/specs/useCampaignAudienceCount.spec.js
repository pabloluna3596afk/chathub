import { defineComponent, h, ref, KeepAlive } from 'vue';
import { mount, flushPromises } from '@vue/test-utils';
import CampaignsAPI from 'dashboard/api/campaigns';
import { useCampaignAudienceCount } from '../useCampaignAudienceCount';

vi.mock('dashboard/api/campaigns', () => ({
  default: { previewAudience: vi.fn() },
}));

const input = {
  inboxId: 1,
  audience: [{ id: 2 }],
  templateParams: { name: 'hello' },
};
const batch = (cursor, id = 1) => ({
  data: {
    total: 4,
    delivery: {
      processed: 2,
      receivable: 1,
      omissions: [{ field: 'body.email', count: 1, contacts: [{ id }] }],
      sample_contact_id: id,
      next_cursor: cursor,
    },
  },
});
const deferred = () => {
  let resolve;
  const promise = new Promise(done => {
    resolve = done;
  });
  return { promise, resolve };
};

describe('campaign audience count chain', () => {
  let wrapper;
  let counter;
  let visible;
  beforeEach(() => {
    vi.useFakeTimers();
    visible = ref(true);
    const Child = defineComponent({
      setup() {
        counter = useCampaignAudienceCount();
        return () => h('div');
      },
    });
    wrapper = mount(
      defineComponent({
        setup: () => () =>
          h(KeepAlive, null, {
            default: () => (visible.value ? h(Child) : null),
          }),
      })
    );
  });
  afterEach(() => {
    wrapper.unmount();
    vi.useRealTimers();
  });

  it('adds each confirmed batch once and combines omissions with a six-contact preview', async () => {
    const last = deferred();
    CampaignsAPI.previewAudience
      .mockResolvedValueOnce(batch(2))
      .mockImplementationOnce(() => last.promise);
    counter.setInput(input, 'a');
    await vi.advanceTimersByTimeAsync(700);
    expect(counter.summary.value).toMatchObject({
      processed: 2,
      receivable: 1,
      complete: false,
      next_cursor: 2,
    });
    expect(counter.isCounting.value).toBe(true);
    const response = batch(null, 2);
    response.data.delivery.omissions[0].contacts = Array.from(
      { length: 8 },
      (_, id) => ({ id: id + 2 })
    );
    last.resolve(response);
    await flushPromises();
    expect(counter.summary.value).toMatchObject({
      processed: 4,
      receivable: 2,
      complete: true,
    });
    expect(counter.summary.value.omissions[0]).toMatchObject({ count: 2 });
    expect(counter.summary.value.omissions[0].contacts).toHaveLength(6);
    expect(
      CampaignsAPI.previewAudience.mock.calls.map(([params]) => params.cursor)
    ).toEqual([null, 2]);
  });

  it('retries from the last confirmed cursor without adding that batch again', async () => {
    CampaignsAPI.previewAudience
      .mockResolvedValueOnce(batch(2))
      .mockRejectedValueOnce(Error('503'))
      .mockResolvedValueOnce(batch(null, 2));
    counter.setInput(input, 'a');
    await vi.advanceTimersByTimeAsync(700);
    expect(counter.hasError.value).toBe(true);
    expect(counter.summary.value.processed).toBe(2);
    await counter.retry();
    expect(
      CampaignsAPI.previewAudience.mock.calls.map(([params]) => params.cursor)
    ).toEqual([null, 2, 2]);
    expect(counter.summary.value).toMatchObject({
      processed: 4,
      receivable: 2,
      complete: true,
    });
    expect(counter.hasError.value).toBe(false);
  });

  it('aborts a replaced input and never adds its late response', async () => {
    const old = deferred();
    CampaignsAPI.previewAudience
      .mockImplementationOnce(() => old.promise)
      .mockResolvedValueOnce(batch(null, 2));
    counter.setInput(input, 'a');
    await vi.advanceTimersByTimeAsync(700);
    const signal = CampaignsAPI.previewAudience.mock.calls[0][1].signal;
    counter.setInput({ ...input, inboxId: 3 }, 'b');
    expect(signal.aborted).toBe(true);
    old.resolve(batch(null));
    await flushPromises();
    expect(counter.summary.value.processed).toBe(0);
    await vi.advanceTimersByTimeAsync(700);
    expect(counter.summary.value).toMatchObject({
      processed: 2,
      receivable: 1,
      complete: true,
    });
  });

  it('aborts on deactivation, ignores the late batch and resumes at the confirmed cursor', async () => {
    const old = deferred();
    CampaignsAPI.previewAudience
      .mockResolvedValueOnce(batch(2))
      .mockImplementationOnce(() => old.promise)
      .mockResolvedValueOnce(batch(null, 2));
    counter.setInput(input, 'a');
    await vi.advanceTimersByTimeAsync(700);
    const signal = CampaignsAPI.previewAudience.mock.calls[1][1].signal;
    visible.value = false;
    await flushPromises();
    expect(signal.aborted).toBe(true);
    old.resolve(batch(null, 2));
    await flushPromises();
    expect(counter.summary.value.processed).toBe(2);
    visible.value = true;
    await flushPromises();
    expect(counter.summary.value.processed).toBe(4);
    expect(CampaignsAPI.previewAudience.mock.calls[2][0].cursor).toBe(2);
  });

  it('cancels on unmount and does not restart a queued debounce', async () => {
    counter.setInput(input, 'a');
    wrapper.unmount();
    await vi.advanceTimersByTimeAsync(700);
    expect(CampaignsAPI.previewAudience).not.toHaveBeenCalled();
  });

  it('aborts an active request on unmount and discards its response', async () => {
    const old = deferred();
    CampaignsAPI.previewAudience.mockImplementationOnce(() => old.promise);
    counter.setInput(input, 'a');
    await vi.advanceTimersByTimeAsync(700);
    const signal = CampaignsAPI.previewAudience.mock.calls[0][1].signal;
    wrapper.unmount();
    expect(signal.aborted).toBe(true);
    old.resolve(batch(null));
    await flushPromises();
    expect(counter.summary.value.processed).toBe(0);
  });

  it('does not recount a completed input when only fixed text changes', async () => {
    CampaignsAPI.previewAudience.mockResolvedValueOnce(batch(null));
    counter.setInput(input, 'a');
    await vi.advanceTimersByTimeAsync(700);
    counter.setInput(
      { ...input, templateParams: { ...input.templateParams, fixed: 'new' } },
      'a'
    );
    await vi.advanceTimersByTimeAsync(700);
    expect(CampaignsAPI.previewAudience).toHaveBeenCalledTimes(1);
  });
});
