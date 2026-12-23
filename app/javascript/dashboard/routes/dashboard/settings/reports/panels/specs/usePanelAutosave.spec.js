import { computed, defineComponent, nextTick, ref } from 'vue';
import { mount, flushPromises } from '@vue/test-utils';
import { usePanelAutosave } from '../usePanelAutosave';

beforeEach(() => vi.useFakeTimers());
afterEach(() => vi.useRealTimers());

it('serializes overlapping writes and saves the newest snapshot after the first finishes', async () => {
  const form = ref({ name: 'Original' });
  let finish;
  const persist = vi
    .fn()
    .mockImplementationOnce(
      () =>
        new Promise(resolve => {
          finish = resolve;
        })
    )
    .mockResolvedValue();
  let save;
  const wrapper = mount(
    defineComponent({
      setup() {
        save = usePanelAutosave(form, {
          enabled: computed(() => true),
          persist,
        });
        return () => null;
      },
    })
  );
  form.value.name = 'First';
  await nextTick();
  await vi.advanceTimersByTimeAsync(650);
  form.value.name = 'Newest';
  await nextTick();
  await vi.advanceTimersByTimeAsync(650);
  expect(persist).toHaveBeenCalledTimes(1);
  finish();
  await flushPromises();
  expect(persist.mock.calls.map(([snapshot]) => snapshot.name)).toEqual([
    'First',
    'Newest',
  ]);
  expect(save.pending.value).toBe(false);
  wrapper.unmount();
});

it('groups a whole drag into one undo and cancels a resize without writing it', async () => {
  const form = ref({ width: 1 });
  const persist = vi.fn().mockResolvedValue();
  let save;
  const wrapper = mount(
    defineComponent({
      setup() {
        save = usePanelAutosave(form, {
          enabled: computed(() => true),
          persist,
        });
        return () => null;
      },
    })
  );
  save.beginInteraction();
  form.value.width = 2;
  await nextTick();
  form.value.width = 4;
  await nextTick();
  await vi.advanceTimersByTimeAsync(1000);
  expect(persist).not.toHaveBeenCalled();
  save.endInteraction();
  await nextTick();
  await vi.advanceTimersByTimeAsync(650);
  expect(persist).toHaveBeenLastCalledWith({ width: 4 });
  save.undo();
  await nextTick();
  await vi.advanceTimersByTimeAsync(650);
  expect(persist).toHaveBeenLastCalledWith({ width: 1 });
  expect(save.canUndo.value).toBe(false);
  save.beginInteraction();
  form.value.width = 3;
  await nextTick();
  save.endInteraction(true);
  await nextTick();
  await vi.advanceTimersByTimeAsync(1000);
  expect(form.value.width).toBe(1);
  expect(persist).toHaveBeenCalledTimes(2);
  wrapper.unmount();
});

it('blocks subsequent writes after a revision conflict until a server reload resets it', async () => {
  const form = ref({ name: 'Original' });
  const persist = vi.fn().mockRejectedValue({ response: { status: 409 } });
  let save;
  const wrapper = mount(
    defineComponent({
      setup() {
        save = usePanelAutosave(form, {
          enabled: computed(() => true),
          persist,
        });
        return () => null;
      },
    })
  );
  form.value.name = 'Conflicting';
  await nextTick();
  await vi.advanceTimersByTimeAsync(650);
  expect(save.conflict.value).toBe(true);
  form.value.name = 'Another';
  await nextTick();
  await vi.advanceTimersByTimeAsync(650);
  expect(persist).toHaveBeenCalledTimes(1);
  save.reset();
  expect(save.pending.value).toBe(false);
  expect(save.conflict.value).toBe(false);
  wrapper.unmount();
});

it('never writes reader changes or the freshly loaded baseline', async () => {
  const form = ref({ name: 'Original' });
  const enabled = ref(false);
  const persist = vi.fn();
  let save;
  const wrapper = mount(
    defineComponent({
      setup() {
        save = usePanelAutosave(form, { enabled, persist });
        return () => null;
      },
    })
  );
  form.value.name = 'Loaded';
  await nextTick();
  save.reset();
  enabled.value = true;
  await vi.advanceTimersByTimeAsync(1000);
  expect(persist).not.toHaveBeenCalled();
  expect(save.canUndo.value).toBe(false);
  enabled.value = false;
  form.value.name = 'Reader';
  await nextTick();
  await vi.advanceTimersByTimeAsync(1000);
  expect(persist).not.toHaveBeenCalled();
  wrapper.unmount();
});

it('keeps incomplete edits undoable while never writing an invalid definition', async () => {
  const form = ref({ name: 'Valid' });
  const persist = vi.fn().mockResolvedValue();
  let save;
  const wrapper = mount(
    defineComponent({
      setup() {
        save = usePanelAutosave(form, {
          enabled: computed(() => true),
          canSave: computed(() => !!form.value.name),
          persist,
        });
        return () => null;
      },
    })
  );
  form.value.name = '';
  await nextTick();
  await vi.advanceTimersByTimeAsync(650);
  expect(persist).not.toHaveBeenCalled();
  expect(save.canUndo.value).toBe(true);
  save.undo();
  await nextTick();
  await vi.advanceTimersByTimeAsync(650);
  expect(form.value.name).toBe('Valid');
  expect(save.pending.value).toBe(false);
  wrapper.unmount();
});
