import { defineComponent, h, reactive, ref } from 'vue';
import { mount } from '@vue/test-utils';
import { providePageSave } from '../usePageSave';
import { useFormSave } from '../useFormSave';

it('keeps a failed section pending and retries only that section', async () => {
  let page;
  const editors = [];
  const requests = [
    vi.fn().mockResolvedValue(true),
    vi.fn().mockResolvedValueOnce(false).mockResolvedValue(true),
  ];
  const Child = defineComponent({
    props: ['index'],
    setup(props) {
      const state = reactive({ name: 'Original' });
      const form = useFormSave({
        read: () => state,
        restore: saved => Object.assign(state, saved),
        persist: requests[props.index],
        label: `Section ${props.index}`,
        errorMessage: 'Failed',
      });
      editors.push({ state, form });
      return () => h('input', { value: state.name });
    },
  });
  const Parent = defineComponent({
    setup() {
      page = providePageSave();
      return () => h('div', [h(Child, { index: 0 }), h(Child, { index: 1 })]);
    },
  });
  const wrapper = mount(Parent);
  expect(page.hasChanges.value).toBe(false);
  editors.forEach(({ state }) => {
    state.name = 'Changed';
  });
  expect(page.hasChanges.value).toBe(true);
  await page.save();
  expect(requests[0]).toHaveBeenCalledTimes(1);
  expect(page.error.value).toBe('Section 1');
  expect(editors[1].state.name).toBe('Changed');
  await page.save();
  expect(requests[0]).toHaveBeenCalledTimes(1);
  expect(requests[1]).toHaveBeenCalledTimes(2);
  expect(page.hasChanges.value).toBe(false);
  editors[0].state.name = 'Another edit';
  page.discard();
  expect(editors[0].state.name).toBe('Changed');
  expect(page.hasChanges.value).toBe(false);
  wrapper.unmount();
});

it('detects manual reversal, restores nested fields and preserves edits during a request', async () => {
  let state;
  let form;
  let finish;
  const wrapper = mount(
    defineComponent({
      setup() {
        state = reactive({ name: 'Original', nested: { value: 1 } });
        form = useFormSave({
          read: () => state,
          restore: saved => Object.assign(state, saved),
          persist: () =>
            new Promise(resolve => {
              finish = resolve;
            }),
          errorMessage: 'Failed',
        });
        return () => h('div');
      },
    })
  );
  state.name = 'Changed';
  state.name = 'Original';
  expect(form.hasChanges.value).toBe(false);
  state.name = 'Submitted';
  const pending = form.save();
  expect(form.saving.value).toBe(true);
  state.name = 'Edited during request';
  finish(true);
  await pending;
  expect(form.hasChanges.value).toBe(true);
  form.discard();
  expect(state.name).toBe('Submitted');
  state.nested.value = 2;
  form.discard();
  expect(state.nested.value).toBe(1);
  wrapper.unmount();
});

it('registers a section owned by the same component without losing it', async () => {
  let page;
  let state;
  const persist = vi.fn().mockResolvedValue(true);
  const wrapper = mount(
    defineComponent({
      setup() {
        page = providePageSave();
        state = reactive({ value: '' });
        useFormSave({
          page,
          read: () => state,
          restore: saved => Object.assign(state, saved),
          persist,
          errorMessage: 'Failed',
        });
        return () => h('div');
      },
    })
  );
  state.value = 'Changed';
  expect(page.hasChanges.value).toBe(true);
  await page.save();
  expect(persist).toHaveBeenCalledOnce();
  expect(page.hasChanges.value).toBe(false);
  wrapper.unmount();
});

it('compares optional empty fields without rewriting the model or save payload', async () => {
  let state;
  let form;
  let payload;
  const wrapper = mount(
    defineComponent({
      setup() {
        state = reactive({
          name: 'Original',
          optional: undefined,
          nullable: null,
          count: 0,
          enabled: false,
        });
        form = useFormSave({
          read: () => state,
          restore: saved => Object.assign(state, saved),
          persist: async () => {
            payload = { ...state };
            return true;
          },
          errorMessage: 'Failed',
        });
        return () => h('div');
      },
    })
  );
  state.optional = 'Draft';
  expect(form.hasChanges.value).toBe(true);
  state.optional = '';
  expect(form.hasChanges.value).toBe(false);
  expect(state.optional).toBe('');
  state.nullable = '';
  expect(form.hasChanges.value).toBe(false);
  state.count = 1;
  expect(form.hasChanges.value).toBe(true);
  state.count = 0;
  state.enabled = true;
  expect(form.hasChanges.value).toBe(true);
  state.enabled = false;
  expect(form.hasChanges.value).toBe(false);
  state.optional = undefined;
  state.nullable = null;
  state.name = 'Saved';
  await form.save();
  expect(payload).toEqual({
    name: 'Saved',
    optional: undefined,
    nullable: null,
    count: 0,
    enabled: false,
  });
  wrapper.unmount();
});

it.each([
  [['original'], ['draft']],
  [3, 4],
  ['original', 'draft'],
])('preserves the value shape when discarding %j', async (original, draft) => {
  let state;
  let form;
  const wrapper = mount(
    defineComponent({
      setup() {
        state = ref(original);
        form = useFormSave({
          read: () => state.value,
          restore: saved => {
            state.value = saved;
          },
          persist: async () => true,
          errorMessage: 'Failed',
        });
        return () => h('div');
      },
    })
  );
  state.value = draft;
  expect(form.hasChanges.value).toBe(true);
  form.discard();
  expect(state.value).toEqual(original);
  expect(form.hasChanges.value).toBe(false);
  wrapper.unmount();
});
