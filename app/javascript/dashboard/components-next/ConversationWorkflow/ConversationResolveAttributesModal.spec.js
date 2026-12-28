import { mount, flushPromises, DOMWrapper } from '@vue/test-utils';
import { ref } from 'vue';
import Modal from './ConversationResolveAttributesModal.vue';

const state = vi.hoisted(() => ({ fields: [] }));
vi.mock('dashboard/composables/useBusinessRulesStatusGuard', () => ({
  useBusinessRulesStatusGuard: () => ({
    allAttributeOptions: ref(state.fields),
    checkStatusChange: () => ({ requiredAttributes: state.fields }),
  }),
}));
vi.mock('dashboard/composables/store', () => ({
  useMapGetter: () => ref(false),
}));
const field = {
  value: 'detail',
  label: 'Detail',
  type: 'text',
  attributeModel: 'conversation',
};
let wrapper;
let anchor;
let submit;
let context;

beforeEach(() => {
  state.fields = [
    field,
    {
      value: 'extra',
      label: 'Extra',
      type: 'text',
      attributeModel: 'conversation',
    },
  ];
  anchor = document.createElement('button');
  anchor.textContent = 'Resolve';
  document.body.append(anchor);
  submit = vi.fn().mockResolvedValue(undefined);
  context = {
    anchor,
    conversation: { id: Math.random(), account_id: 1 },
    status: 'resolved',
    submit,
  };
  wrapper = mount(Modal, {
    props: { conversationId: 1 },
    attachTo: document.body,
  });
});
afterEach(() => {
  wrapper.unmount();
  document.body.innerHTML = '';
});

describe('resolution popover', () => {
  it('is invisible before the resolution attempt and focuses its labelled first field', async () => {
    expect(document.querySelector('[data-resolution-form]')).toBeNull();
    await wrapper.vm.open([field], {}, context);
    await flushPromises();
    const dialog = document.querySelector('[role="dialog"]');
    expect(dialog).not.toBeNull();
    expect(
      document.getElementById(dialog.getAttribute('aria-labelledby'))
    ).not.toBeNull();
    expect(document.activeElement.getAttribute('aria-label')).toBe('Detail');
    expect(document.querySelector('label').htmlFor).toBe(
      document.activeElement.id
    );
    expect(document.querySelector('button[type="submit"]').disabled).toBe(true);
    wrapper.vm.close(true);
    expect(document.activeElement).toBe(anchor);
  });

  it('keeps edits and the error beside the field after saving fails, then retries', async () => {
    state.fields = [field];
    submit.mockRejectedValueOnce({
      response: {
        status: 422,
        data: { errors: { detail: ['Invalid detail'] } },
      },
    });
    await wrapper.vm.open([field], {}, context);
    await flushPromises();
    const input = new DOMWrapper(document.body).get('input');
    await input.setValue('draft');
    document
      .querySelector('[data-resolution-form]')
      .dispatchEvent(new Event('submit', { bubbles: true, cancelable: true }));
    await flushPromises();
    expect(document.querySelector('[role="alert"]').textContent).toContain(
      'Invalid detail'
    );
    expect(input.element.value).toBe('draft');
    expect(input.attributes('aria-describedby')).toBe(
      document.querySelector('[role="alert"]').id
    );
    await input.setValue('fixed');
    document
      .querySelector('[data-resolution-form]')
      .dispatchEvent(new Event('submit', { bubbles: true, cancelable: true }));
    await flushPromises();
    expect(submit).toHaveBeenLastCalledWith(
      expect.objectContaining({ attributes: { detail: 'fixed' } })
    );
    expect(document.querySelector('[data-resolution-form]')).toBeNull();
  });

  it('adds an unexpected 422 field without discarding the current draft', async () => {
    state.fields = [field];
    await wrapper.vm.open([field], {}, context);
    await new DOMWrapper(document.body).get('input').setValue('draft');
    state.fields.push({
      value: 'extra',
      label: 'Extra',
      type: 'text',
      attributeModel: 'conversation',
    });
    await wrapper.vm.setError({
      response: {
        status: 422,
        data: {
          errors: {
            status: [
              { attribute_key: 'extra', attribute_model: 'conversation' },
            ],
          },
        },
      },
    });
    expect(document.querySelectorAll('[data-resolve-field]')).toHaveLength(2);
    expect(document.querySelector('input').value).toBe('draft');
  });

  it('closes on conversation change', async () => {
    await wrapper.vm.open([field], {}, context);
    await wrapper.setProps({ conversationId: 2 });
    expect(document.querySelector('[data-resolution-form]')).toBeNull();
  });

  it('restores focus on Escape and retains the edited draft when reopened', async () => {
    await wrapper.vm.open([field], {}, context);
    await new DOMWrapper(document.body).get('input').setValue('draft');
    document.activeElement.dispatchEvent(
      new KeyboardEvent('keydown', { key: 'Escape', bubbles: true })
    );
    await flushPromises();
    expect(document.querySelector('[data-resolution-form]')).toBeNull();
    expect(document.activeElement).toBe(anchor);
    await wrapper.vm.open([field], {}, context);
    expect(document.querySelector('input').value).toBe('draft');
  });

  it('announces a server note blocker without inventing an attribute', async () => {
    state.fields = [];
    await wrapper.vm.open([], {}, context);
    await wrapper.vm.setError({
      response: {
        status: 422,
        data: { errors: { status: [{ code: 'require_private_note' }] } },
      },
    });
    expect(document.querySelectorAll('[data-resolve-field]')).toHaveLength(0);
    expect(document.querySelector('[role="alert"]').textContent).toContain(
      'BUSINESS_RULES.STATUS_ERRORS.missing_private_note'
    );
    expect(document.querySelector('button[type="submit"]').disabled).toBe(true);
  });

  it('returns focus to the menu when the header Resolver is hidden', async () => {
    const hidden = document.createElement('button');
    hidden.setAttribute('data-resolve-button-measure', '');
    hidden.style.visibility = 'hidden';
    const menu = document.createElement('button');
    menu.setAttribute('data-resolve-menu-anchor', '');
    document.body.append(hidden, menu);
    vi.spyOn(hidden, 'getClientRects').mockReturnValue([new DOMRect()]);
    vi.spyOn(menu, 'getClientRects').mockReturnValue([new DOMRect()]);
    await wrapper.vm.open([field], {}, { ...context, anchor: undefined });
    document.activeElement.dispatchEvent(
      new KeyboardEvent('keydown', { key: 'Escape', bubbles: true })
    );
    await flushPromises();
    expect(document.activeElement).toBe(menu);
  });
});
