import VueDOMPurifyHTML from 'vue-dompurify-html';
import { flushPromises, shallowMount } from '@vue/test-utils';
import EventModal from '../EventModal.vue';
import CalendarAPI from 'dashboard/api/integrations/calendar';
import ContactAPI from 'dashboard/api/contacts';
import en from 'dashboard/i18n/locale/en/calendarInvitation.json';
import es from 'dashboard/i18n/locale/es/calendarInvitation.json';

vi.mock('vue-i18n', () => ({
  useI18n: () => ({
    t: (key, values) =>
      key.endsWith('_CHANGED') ? `${values.from} \u2192 ${values.to}` : key,
    locale: { value: 'es' },
  }),
}));

vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));
vi.mock('dashboard/api/contacts', () => ({
  default: {
    search: vi.fn().mockResolvedValue({ data: { payload: [] } }),
    update: vi.fn(),
  },
}));

const contactStore = vi.hoisted(() => ({ dispatch: vi.fn() }));

vi.mock('dashboard/composables/store', () => ({
  useMapGetter: () => ({ value: { name: 'Pablo' } }),
  useStore: () => contactStore,
}));
vi.mock('dashboard/composables/useAccount', () => ({
  useAccount: () => ({ currentAccount: { value: { name: 'Clínica Sol' } } }),
}));

vi.mock('dashboard/api/integrations/calendar', () => ({
  default: {
    getEventInvitation: vi
      .fn()
      .mockResolvedValue({ data: { payload: { emails: [] } } }),
    createEvent: vi.fn(),
    deleteEvent: vi.fn().mockResolvedValue({ data: { payload: {} } }),
    updateEvent: vi.fn(),
    lockEvent: vi.fn().mockResolvedValue({}),
    unlockEvent: vi.fn(),
    getCalendars: vi.fn().mockImplementation(async () => ({
      data: { payload: [{ id: 'cal-1' }] },
    })),
    getConfirmationTemplate: vi.fn().mockResolvedValue({
      data: {
        template: {
          id: 'confirmed',
          name: 'cita_confirmacion',
          language: 'es',
          category: 'UTILITY',
          status: 'APPROVED',
          components: [],
        },
      },
    }),
    getInvitation: vi.fn().mockResolvedValue({ data: {} }),
  },
}));

beforeEach(() => {
  CalendarAPI.deleteEvent.mockResolvedValue({ data: { payload: {} } });
  CalendarAPI.getConfirmationTemplate.mockResolvedValue({
    data: {
      template: {
        id: 'confirmed',
        name: 'cita_confirmacion',
        language: 'es',
        category: 'UTILITY',
        status: 'APPROVED',
        components: [],
      },
    },
  });
  CalendarAPI.getCalendars.mockResolvedValue({
    data: { payload: [{ id: 'cal-1' }] },
  });
});

const mountModal = (props = {}) =>
  shallowMount(EventModal, {
    props: {
      connections: [{ id: 1, email: 'a@b.c' }],

      ...props,
    },
    global: {
      plugins: [VueDOMPurifyHTML],
      mocks: { $t: key => key },
      stubs: {
        EventBookingPicker: {
          name: 'EventBookingPicker',
          emits: ['mode', 'blocked', 'selection', 'service'],
          mounted() {
            this.$emit('mode', false);
            this.$emit('blocked', false);
          },
          template: '<div data-testid="booking-picker" />',
        },
        CreateNewContactDialog: {
          name: 'CreateNewContactDialog',
          setup: () => ({ dialogRef: { open: vi.fn() }, onSuccess: vi.fn() }),
          template: '<div />',
        },
        EventDetails: false,
        EventNoticePreview: false,
        EventTimeFields: false,
        EventActivity: false,
        Dialog: {
          name: 'Dialog',
          props: ['showConfirmButton'],
          template:
            '<div><slot /><footer><slot name="footer" /></footer></div>',
          methods: { open() {}, close() {} },
        },
        TabBar: true,
        InvitationEditor: false,
      },
    },
  });

const openWithConversation = async wrapper => {
  await wrapper.vm.open({
    mode: 'edit',
    defaults: {
      connectionId: '1',
      calendarId: 'cal-1',
      conversationId: 9,
      contactId: 1,
      contactPhoneNumber: '+593990000099',
    },
  });
  await flushPromises();
};

describe('EventModal customer notification', () => {
  it.each([false, true])(
    'R4-02 sends a new Google invitation only after explicit consent: %s',
    async consent => {
      CalendarAPI.getEventInvitation.mockResolvedValueOnce({
        data: { payload: { emails: [] } },
      });
      CalendarAPI.updateEvent.mockResolvedValueOnce({ data: { payload: {} } });
      const wrapper = mountModal();
      await wrapper.vm.open({
        mode: 'edit',
        event: {
          id: 'google-choice',
          connection_id: 1,
          calendar_id: 'cal-1',
          summary: 'Visit',
          start: '2030-01-15T10:00:00-05:00',
          end: '2030-01-15T10:30:00-05:00',
          contact: { id: 1, name: 'Customer', email: 'contact@example.test' },
        },
      });
      await flushPromises();
      const checkbox = wrapper.getComponent(
        '[data-testid="send-google-invitation"]'
      );
      expect(checkbox.props('modelValue')).toBe(false);
      if (consent) checkbox.vm.$emit('update:modelValue', true);
      await flushPromises();
      wrapper.findComponent({ name: 'Dialog' }).vm.$emit('confirm');
      await flushPromises();
      expect(CalendarAPI.updateEvent).toHaveBeenCalledWith(
        'google-choice',
        expect.objectContaining({ send_google_invitation: consent })
      );
      const body = CalendarAPI.updateEvent.mock.calls.at(-1)[1];
      expect(body.attendee_email).toBe(
        consent ? 'contact@example.test' : undefined
      );
      wrapper.unmount();
    }
  );

  it('R4-02 uses the actual guest list and never replaces it with the contact email', async () => {
    CalendarAPI.getEventInvitation.mockResolvedValueOnce({
      data: { payload: { emails: ['invited@example.test'] } },
    });
    CalendarAPI.updateEvent.mockResolvedValueOnce({ data: { payload: {} } });
    const wrapper = mountModal();
    await wrapper.vm.open({
      mode: 'edit',
      event: {
        id: 'guest-event',
        connection_id: 1,
        calendar_id: 'cal-1',
        summary: 'Visit',
        start: '2030-01-15T10:00:00-05:00',
        end: '2030-01-15T10:30:00-05:00',
        contact: { id: 1, name: 'Customer', email: 'other@example.test' },
      },
    });
    await flushPromises();
    expect(
      wrapper.find('[data-testid="send-google-invitation"]').exists()
    ).toBe(false);
    expect(
      wrapper.get('[data-testid="google-update-recipients"]').text()
    ).toContain('APPOINTMENTS_SETUP.GOOGLE_CHANGE_NOTICE');
    expect(CalendarAPI.getEventInvitation).toHaveBeenCalledWith(
      'guest-event',
      { connection_id: '1', calendar_id: 'cal-1' },
      expect.objectContaining({ signal: expect.any(AbortSignal) })
    );
    wrapper.findComponent({ name: 'Dialog' }).vm.$emit('confirm');
    await flushPromises();
    expect(
      CalendarAPI.updateEvent.mock.calls.at(-1)[1].attendee_email
    ).toBeUndefined();
    wrapper.unmount();
  });

  it('R4-01 keeps the WhatsApp decision visible in compact booking and sends the unchecked choice', async () => {
    CalendarAPI.createEvent.mockResolvedValue({ data: { payload: {} } });
    const wrapper = mountModal();
    await wrapper.vm.open({
      defaults: {
        connectionId: 1,
        calendarId: 'cal-1',
        contactId: 1,
        contactPhoneNumber: '+593990000099',
        sendToContact: true,
      },
    });
    await flushPromises();
    wrapper
      .findComponent({ name: 'EventBookingPicker' })
      .vm.$emit('mode', true);
    wrapper.getComponent({ name: 'EventBookingPicker' }).vm.$emit('service', 2);
    wrapper
      .findComponent({ name: 'EventBookingPicker' })
      .vm.$emit('selection', {
        start: '2030-01-15T10:00:00-05:00',
        end: '2030-01-15T10:30:00-05:00',
        connection_id: 1,
        calendar_id: 'cal-1',
        summary: 'Visit',
        calendar_service_id: 2,
      });
    await flushPromises();
    const decision = wrapper.getComponent(
      '[data-testid="send-whatsapp-template"]'
    );
    expect(decision.props('modelValue')).toBe(true);
    decision.vm.$emit('update:modelValue', false);
    await flushPromises();
    wrapper.findComponent({ name: 'Dialog' }).vm.$emit('confirm');
    await flushPromises();
    expect(CalendarAPI.createEvent).toHaveBeenCalledWith(
      expect.objectContaining({
        send_whatsapp_template: false,
        appointment_status: 'confirmed',
      })
    );
    wrapper.unmount();
  });
  it.each(['getInvitation', 'getConfirmationTemplate'])(
    'keeps preview disabled if %s fails instead of opening an empty message',
    async method => {
      CalendarAPI[method].mockRejectedValueOnce(new Error('Network error'));
      const wrapper = mountModal();
      await openWithConversation(wrapper);
      expect(
        wrapper.getComponent('[data-testid="message-preview-toggle"]').vm.$attrs
          .disabled
      ).toBe(true);
      wrapper.unmount();
    }
  );

  it('keeps an untouched missing contact neutral and disables preview and delivery', async () => {
    const wrapper = mountModal();
    await wrapper.vm.open();
    await flushPromises();
    expect(
      wrapper
        .get('[data-testid="appointment-contact"]')
        .attributes('aria-invalid')
    ).toBe('false');
    expect(wrapper.find('[data-testid="appointment-notices"]').exists()).toBe(
      false
    );
    expect(
      wrapper.find('[data-testid="appointment-conversation"]').exists()
    ).toBe(false);
    expect(wrapper.find('[data-testid="notice-details"]').exists()).toBe(false);
    wrapper.unmount();
  });

  it.each(Object.keys(es.CALENDAR_INVITATION.MODAL.BLOCKED))(
    'explains %s beside the disabled toggle and in the preview',
    async reason => {
      CalendarAPI.getConfirmationTemplate.mockResolvedValue({
        data: { template: null, available: false, unavailable_reason: reason },
      });
      const wrapper = mountModal();
      await openWithConversation(wrapper);
      const message = `CALENDAR_INVITATION.MODAL.BLOCKED.${reason}`;
      expect(
        wrapper.getComponent('[data-testid="send-whatsapp-template"]').vm
          .$attrs['aria-disabled']
      ).toBe(true);
      expect(
        wrapper
          .getComponent('[data-testid="send-whatsapp-template"]')
          .element.closest('[data-testid=appointment-notices]').parentElement
          .textContent
      ).toContain(message);
      await wrapper
        .get('[data-testid="message-preview-toggle"]')
        .trigger('click');
      expect(
        wrapper.get('[data-testid="whatsapp-off-reason"]').text()
      ).toContain(message);
      wrapper.unmount();
    }
  );

  it.each([['', 'NO_NUMBER']])(
    'explains a selected contact with phone %s before a conversation is linked',
    async (phone, key) => {
      const wrapper = mountModal();
      await wrapper.vm.open({
        mode: 'edit',
        defaults: { connectionId: 1, contactId: 5, contactPhoneNumber: phone },
      });
      await flushPromises();
      expect(
        wrapper
          .getComponent('[data-testid="send-whatsapp-template"]')
          .element.closest('[data-testid=appointment-notices]').parentElement
          .textContent
      ).toContain(`CALENDAR_INVITATION.MODAL.${key}`);
      expect(
        wrapper.getComponent('[data-testid="send-whatsapp-template"]').vm
          .$attrs['aria-disabled']
      ).toBe(true);
      wrapper.unmount();
    }
  );

  it.each(['confirmed', 'none'])(
    'disables notices for existing %s appointments',
    async status => {
      const wrapper = mountModal();
      await wrapper.vm.open({
        mode: 'edit',
        event: {
          id: 'existing',
          summary: 'Cita',
          appointment_status: status,
          connection_id: 1,
          calendar_id: 'cal-1',
          start: '2030-01-15T10:00:00-05:00',
          end: '2030-01-15T10:30:00-05:00',
          contact: { id: 1, name: 'Ana', phone_number: '+593990000099' },
          conversation: { id: 9 },
        },
      });
      await flushPromises();
      const toggle = wrapper.getComponent(
        '[data-testid="send-whatsapp-template"]'
      );
      expect(toggle.vm.$attrs['aria-disabled']).toBe(true);
      await wrapper
        .get('[data-status="pending_confirmation"]')
        .trigger('click');
      expect(toggle.vm.$attrs['aria-disabled']).toBe(false);
      expect(wrapper.find('[data-status="none"]').exists()).toBe(false);
      wrapper.unmount();
    }
  );

  it('cancels from view with a simple confirmation, without opening the editor or asking for a reason', async () => {
    const wrapper = mountModal();
    await wrapper.vm.open({
      event: {
        id: 'saved',
        summary: 'Consulta guardada',
        appointment_status: 'pending_confirmation',
        connection_id: 1,
        calendar_id: 'cal-1',
        etag: 'etag-1',
        start: '2030-01-15T10:00:00-05:00',
        end: '2030-01-15T10:30:00-05:00',
      },
    });
    await flushPromises();
    const cancel = wrapper.getComponent('[data-testid="cancel-appointment"]');
    expect(cancel.props('intent')).toBe('destructive');
    await cancel.trigger('click');
    await flushPromises();
    expect(CalendarAPI.deleteEvent).not.toHaveBeenCalled();
    expect(CalendarAPI.lockEvent).not.toHaveBeenCalled();
    expect(wrapper.find('[data-testid="appointment-readonly"]').exists()).toBe(
      true
    );
    expect(wrapper.findAllComponents({ name: 'Input' })).toHaveLength(0);
    await wrapper
      .get('[data-testid="confirm-cancel-appointment"]')
      .trigger('click');
    await flushPromises();
    expect(CalendarAPI.lockEvent).toHaveBeenCalled();
    expect(CalendarAPI.deleteEvent).toHaveBeenCalledWith('saved', {
      connection_id: '1',
      calendar_id: 'cal-1',
      etag: 'etag-1',
      note: 'SIDEBAR.CALENDAR_PAGE.MODAL.DELETE',
      send_whatsapp_template: false,
    });
    expect(CalendarAPI.unlockEvent).toHaveBeenCalled();
    expect(CalendarAPI.updateEvent).not.toHaveBeenCalled();
    wrapper.unmount();
  });

  it('offers an explicit WhatsApp switch off by default', async () => {
    const wrapper = mountModal();
    await openWithConversation(wrapper);
    const toggle = wrapper.getComponent(
      '[data-testid="send-whatsapp-template"]'
    );
    expect(toggle.props('modelValue')).toBe(false);
    expect(toggle.vm.$attrs['aria-disabled']).toBe(false);
    toggle.vm.$emit('update:modelValue', true);
    await flushPromises();
    expect(wrapper.find('[data-testid="appointment-status"]').exists()).toBe(
      false
    );
    expect(wrapper.get('[data-testid="creation-status"]').text()).toBe(
      'CALENDAR_INVITATION.MODAL.CREATED_PENDING'
    );
    expect(wrapper.get('[data-testid="notice-mode"]').text()).toBe(
      'CALENDAR_INVITATION.MODAL.TEMPLATE_MODE'
    );
    wrapper.unmount();
  });

  it('uses the status resource and free mode in a readonly WhatsApp preview without saving', async () => {
    CalendarAPI.getConfirmationTemplate.mockResolvedValue({
      data: {
        available: true,
        mode: 'free',
        template: {
          name: 'confirmation_v2',
          language: 'es',
          components: [
            {
              type: 'BODY',
              text: 'Hola {{nombre}}, {{cita}}: {{fecha}} {{hora}}',
            },
            {
              type: 'BUTTONS',
              buttons: ['Confirmar', 'Reagendar', 'Cancelar'].map(text => ({
                type: 'QUICK_REPLY',
                text,
              })),
            },
          ],
        },
      },
    });
    const wrapper = mountModal();
    await openWithConversation(wrapper);
    wrapper
      .getComponent('[data-testid="send-whatsapp-template"]')
      .vm.$emit('update:modelValue', true);
    await flushPromises();
    await wrapper
      .get('[data-testid="message-preview-toggle"]')
      .trigger('click');
    await flushPromises();
    expect(wrapper.find('[data-testid="whatsapp-mode"]').exists()).toBe(false);
    expect(
      wrapper.getComponent({ name: 'WhatsAppBubble' }).props('buttons')
    ).toEqual(
      ['Confirmar', 'Reagendar', 'Cancelar'].map(text => ({
        text,
        type: 'QUICK_REPLY',
      }))
    );
    expect(wrapper.findAllComponents({ name: 'TextArea' })).toHaveLength(0);
    expect(CalendarAPI.createEvent).not.toHaveBeenCalled();
    wrapper
      .getComponent('[data-testid="send-whatsapp-template"]')
      .vm.$emit('update:modelValue', false);
    await flushPromises();
    expect(wrapper.findComponent({ name: 'WhatsAppBubble' }).exists()).toBe(
      true
    );
    expect(
      wrapper.get('[data-testid="whatsapp-preview-channel"]').classes()
    ).toContain('opacity-50');
    expect(wrapper.text()).toContain('CALENDAR_INVITATION.MODAL.NOT_SENT');
    wrapper.unmount();
  });

  it('requests cancellation and reschedule resources while keeping Google independent of Meet', async () => {
    const wrapper = mountModal();
    await wrapper.vm.open({
      mode: 'edit',
      event: {
        id: 'preview',
        summary: 'Consultation',
        connection_id: 1,
        calendar_id: 'cal-1',
        start: '2030-01-15T10:00:00-05:00',
        end: '2030-01-15T10:30:00-05:00',
        conversation: { id: 9 },
        contact: { id: 1, email: 'ana@example.test' },
        appointment_status: 'rescheduled',
      },
    });
    await flushPromises();
    expect(CalendarAPI.getConfirmationTemplate).toHaveBeenLastCalledWith(
      undefined,
      expect.objectContaining({ contactId: 1, reason: 'confirmation' })
    );
    await wrapper
      .get('[data-testid="message-preview-toggle"]')
      .trigger('click');
    await flushPromises();
    expect(wrapper.find('[data-testid="invitation-preview"]').exists()).toBe(
      true
    );
    wrapper.findAllComponents({ name: 'Dialog' }).at(-1).vm.$emit('close');
    expect(wrapper.find('[data-status="cancelled"]').exists()).toBe(false);
    wrapper
      .getComponent('[data-testid="cancel-appointment"]')
      .vm.$emit('click');
    await flushPromises();
    expect(CalendarAPI.getConfirmationTemplate).toHaveBeenLastCalledWith(
      undefined,
      expect.objectContaining({ contactId: 1, reason: 'cancellation' })
    );
    wrapper.unmount();
  });

  it('retains an explicit eligible creation default and never automatically resends while editing', async () => {
    const wrapper = mountModal();
    await wrapper.vm.open({
      mode: 'edit',
      defaults: {
        connectionId: '1',
        calendarId: 'cal-1',
        contactId: 1,
        contactPhoneNumber: '+593990000099',
        conversationId: 9,
        sendToContact: true,
      },
    });
    await flushPromises();
    expect(
      wrapper
        .getComponent('[data-testid="send-whatsapp-template"]')
        .props('modelValue')
    ).toBe(true);
    await wrapper.vm.open({
      mode: 'edit',
      event: {
        id: 'e1',
        summary: 'Cita',
        start: '2030-01-15T10:00:00-05:00',
        end: '2030-01-15T10:30:00-05:00',
        connection_id: 1,
        calendar_id: 'cal-1',
        contact: { id: 1, name: 'Ana', phone_number: '+593990000099' },
        conversation: { id: 9 },
        bot_followup_policy: { enabled: true },
      },
      defaults: { sendToContact: true },
    });
    await flushPromises();
    expect(
      wrapper
        .getComponent('[data-testid="send-whatsapp-template"]')
        .props('modelValue')
    ).toBe(false);
    wrapper.unmount();
  });

  it('previews a reschedule notice while preserving the pending appointment status', async () => {
    CalendarAPI.getConfirmationTemplate.mockResolvedValue({
      data: {
        available: true,
        mode: 'free',
        template: {
          name: 'cita_confirmacion',
          language: 'es',
          components: [
            {
              type: 'BODY',
              text: 'Hola {{nombre}}, {{cita}} {{fecha}} {{hora}}',
            },
            { type: 'BUTTONS', buttons: [] },
          ],
        },
      },
    });
    CalendarAPI.updateEvent.mockResolvedValue({ data: { payload: {} } });
    const wrapper = mountModal();
    await wrapper.vm.open({
      mode: 'edit',
      event: {
        id: 'pending-event',
        summary: 'Consulta',
        appointment_status: 'pending_confirmation',
        connection_id: 1,
        calendar_id: 'cal-1',
        etag: 'etag-1',
        start: '2030-01-15T10:00:00-05:00',
        end: '2030-01-15T10:30:00-05:00',
        conversation: { id: 9 },
        contact: { id: 1, name: 'Ana', phone_number: '+593990000099' },
      },
    });
    await flushPromises();
    wrapper
      .findAllComponents({ name: 'TimeField' })[0]
      .vm.$emit('update:modelValue', '11:00');
    await flushPromises();

    expect(CalendarAPI.getConfirmationTemplate).toHaveBeenLastCalledWith(
      undefined,
      expect.objectContaining({ contactId: 1, reason: 'reschedule' })
    );
    wrapper
      .getComponent('[data-testid="send-whatsapp-template"]')
      .vm.$emit('update:modelValue', true);
    await flushPromises();
    await wrapper
      .get('[data-testid="message-preview-toggle"]')
      .trigger('click');
    await flushPromises();
    expect(wrapper.find('[data-testid="whatsapp-mode"]').exists()).toBe(false);
    wrapper.findComponent({ name: 'Dialog' }).vm.$emit('confirm');
    await flushPromises();
    expect(CalendarAPI.updateEvent).toHaveBeenCalledWith(
      'pending-event',
      expect.objectContaining({
        appointment_status: 'pending_confirmation',
        send_whatsapp_template: true,
      })
    );
    wrapper.unmount();
  });

  it('disables WhatsApp when the conversation has no eligible template', async () => {
    CalendarAPI.getConfirmationTemplate.mockResolvedValueOnce({
      data: { template: null },
    });
    const wrapper = mountModal();
    await openWithConversation(wrapper);
    expect(
      wrapper.getComponent('[data-testid="send-whatsapp-template"]').vm.$attrs[
        'aria-disabled'
      ]
    ).toBe(true);
    expect(
      wrapper
        .getComponent('[data-testid="send-whatsapp-template"]')
        .element.closest('[data-testid=appointment-notices]').parentElement
        .textContent
    ).toContain('CALENDAR_INVITATION.MODAL.TEMPLATE_REQUIRED');
    wrapper.unmount();
  });
});

describe('EventModal appointment status', () => {
  it('waits for both real messages before enabling preview after choosing a contact', async () => {
    let resolveGoogle;
    let resolveWhatsapp;
    CalendarAPI.getInvitation.mockImplementationOnce(
      () =>
        new Promise(resolve => {
          resolveGoogle = resolve;
        })
    );
    CalendarAPI.getConfirmationTemplate.mockImplementationOnce(
      () =>
        new Promise(resolve => {
          resolveWhatsapp = resolve;
        })
    );
    const wrapper = mountModal();
    const opening = wrapper.vm.open({
      defaults: {
        connectionId: 1,
        calendarId: 'cal-1',
        contactId: 1,
        contactName: 'Ana',
        contactEmail: 'ana@example.test',
        contactPhoneNumber: '+593990000099',
      },
    });
    await flushPromises();
    const preview = wrapper.getComponent(
      '[data-testid="message-preview-toggle"]'
    );
    expect(preview.attributes('disabled')).toBe('true');
    resolveWhatsapp({
      data: {
        available: true,
        template: {
          name: 'confirmation',
          language: 'es',
          components: [{ type: 'BODY', text: 'Confirmación para {{nombre}}' }],
        },
      },
    });
    await flushPromises();
    expect(preview.attributes('disabled')).toBe('true');
    resolveGoogle({ data: { template: 'Invitación para {{nombre}}' } });
    await opening;
    await flushPromises();
    expect(preview.attributes('disabled')).toBe('false');
    await preview.trigger('click');
    expect(wrapper.get('[data-testid="invitation-preview"]').text()).toBe(
      'Invitación para Ana'
    );
    expect(wrapper.getComponent({ name: 'WhatsAppBubble' }).props('body')).toBe(
      'Confirmación para Ana'
    );
    wrapper.unmount();
  });
  it('only offers Meet inside an active Google invitation and clears it when turned off', async () => {
    CalendarAPI.createEvent.mockResolvedValue({ data: { payload: {} } });
    const wrapper = mountModal();
    await wrapper.vm.open({
      defaults: {
        connectionId: 1,
        calendarId: 'cal-1',
        start: '2030-01-15T10:00:00-05:00',
        contactId: 1,
        contactEmail: 'ana@example.test',
      },
    });
    await flushPromises();
    expect(wrapper.find('[data-testid="include-google-meet"]').exists()).toBe(
      false
    );
    const google = wrapper.getComponent(
      '[data-testid="send-google-invitation"]'
    );
    google.vm.$emit('update:modelValue', true);
    await flushPromises();
    wrapper
      .getComponent('[data-testid="include-google-meet"]')
      .vm.$emit('update:modelValue', true);
    await flushPromises();
    google.vm.$emit('update:modelValue', false);
    await flushPromises();
    expect(wrapper.find('[data-testid="include-google-meet"]').exists()).toBe(
      false
    );
    google.vm.$emit('update:modelValue', true);
    await flushPromises();
    expect(
      wrapper
        .getComponent('[data-testid="include-google-meet"]')
        .props('modelValue')
    ).toBe(false);
    google.vm.$emit('update:modelValue', false);
    wrapper
      .findAllComponents({ name: 'Input' })
      .find(
        input => input.props('label') === 'SIDEBAR.CALENDAR_PAGE.MODAL.TITLE'
      )
      .vm.$emit('update:modelValue', 'Consulta');
    await flushPromises();
    wrapper.findComponent({ name: 'Dialog' }).vm.$emit('confirm');
    await flushPromises();
    expect(CalendarAPI.createEvent).toHaveBeenCalledWith(
      expect.objectContaining({
        include_meet: false,
        send_google_invitation: false,
        appointment_status: 'confirmed',
      })
    );
    wrapper.unmount();
  });

  it('shows both full previews while off, using the real preview resource without making it deliverable', async () => {
    CalendarAPI.getInvitation.mockResolvedValueOnce({
      data: { template: 'Hola {{nombre}}, {{motivo}}' },
    });
    CalendarAPI.getConfirmationTemplate.mockResolvedValueOnce({
      data: {
        template: null,
        available: false,
        unavailable_reason: 'no_whatsapp_inbox',
        mode: 'template',
        preview_source: 'canonical',
        preview_template: {
          name: 'cita_confirmacion',
          language: 'es',
          components: [
            { type: 'BODY', text: 'Hola {{nombre}}, confirma {{cita}}' },
            {
              type: 'BUTTONS',
              buttons: [{ type: 'QUICK_REPLY', text: 'Confirmar' }],
            },
          ],
        },
      },
    });
    const wrapper = mountModal();
    await wrapper.vm.open({
      defaults: {
        connectionId: 1,
        calendarId: 'cal-1',
        contactId: 1,
        contactName: 'Ana',
        contactEmail: 'ana@example.test',
        contactPhoneNumber: '+593990000099',
      },
    });
    await flushPromises();
    wrapper
      .findAllComponents({ name: 'Input' })
      .find(
        input => input.props('label') === 'SIDEBAR.CALENDAR_PAGE.MODAL.TITLE'
      )
      .vm.$emit('update:modelValue', 'Consulta');
    await wrapper
      .get('[data-testid="message-preview-toggle"]')
      .trigger('click');
    expect(wrapper.get('[data-testid="invitation-preview"]').text()).toBe(
      'Hola Ana, Consulta'
    );
    expect(
      wrapper.getComponent({ name: 'WhatsAppBubble' }).props()
    ).toMatchObject({
      body: 'Hola Ana, confirma Consulta',
      buttons: [{ type: 'QUICK_REPLY', text: 'Confirmar' }],
    });
    expect(
      wrapper.get('[data-testid="google-preview-channel"]').classes()
    ).toContain('opacity-50');
    expect(
      wrapper.get('[data-testid="whatsapp-preview-channel"]').classes()
    ).toContain('opacity-50');
    expect(wrapper.get('[data-testid="whatsapp-off-reason"]').text()).toContain(
      'CALENDAR_INVITATION.MODAL.BLOCKED.no_whatsapp_inbox'
    );
    expect(wrapper.find('[data-testid="whatsapp-mode"]').exists()).toBe(false);
    expect(
      wrapper
        .getComponent('[data-testid="send-whatsapp-template"]')
        .props('disabled')
    ).toBe(true);
    expect(CalendarAPI.createEvent).not.toHaveBeenCalled();
    expect(CalendarAPI.updateEvent).not.toHaveBeenCalled();
    wrapper.unmount();
  });

  it('clears an alternate email and confirmation options when changing or removing the contact', async () => {
    CalendarAPI.createEvent.mockResolvedValue({ data: { payload: {} } });
    const wrapper = mountModal();
    await wrapper.vm.open({
      defaults: {
        connectionId: 1,
        calendarId: 'cal-1',
        start: '2030-01-15T10:00:00-05:00',
      },
    });
    await flushPromises();
    expect(
      wrapper.getComponent({ name: 'TagInput' }).props('focusOnMount')
    ).toBe(false);
    wrapper.getComponent({ name: 'TagInput' }).vm.$emit('add', {
      contact: {
        id: 1,
        name: 'Sin correo',
        phone_number: '+593990000099',
      },
    });
    await flushPromises();
    const email = wrapper
      .findAllComponents({ name: 'Input' })
      .find(input => input.props('type') === 'email');
    email.vm.$emit('update:modelValue', 'alternate@example.test');
    wrapper
      .getComponent('[data-testid="send-whatsapp-template"]')
      .vm.$emit('update:modelValue', true);
    await flushPromises();
    wrapper
      .getComponent('[data-testid="send-google-invitation"]')
      .vm.$emit('update:modelValue', true);
    await flushPromises();
    wrapper
      .getComponent('[data-testid="include-google-meet"]')
      .vm.$emit('update:modelValue', true);
    wrapper
      .findAllComponents({ name: 'Button' })
      .find(
        button =>
          button.attributes('aria-label') ===
          'CALENDAR_INVITATION.MODAL.CHANGE_CONTACT'
      )
      .vm.$emit('click');
    await flushPromises();
    expect(wrapper.find('[data-testid="appointment-notices"]').exists()).toBe(
      false
    );
    expect(wrapper.get('[data-testid="creation-status"]').text()).toBe(
      'CALENDAR_INVITATION.MODAL.CREATED_CONFIRMED'
    );
    expect(wrapper.find('[data-testid="google-meet-option"]').exists()).toBe(
      false
    );
    expect(
      wrapper.getComponent({ name: 'TagInput' }).props('focusOnMount')
    ).toBe(true);
    wrapper
      .findAllComponents({ name: 'Input' })
      .find(
        input => input.props('label') === 'SIDEBAR.CALENDAR_PAGE.MODAL.TITLE'
      )
      .vm.$emit('update:modelValue', 'Consulta');
    await flushPromises();
    wrapper.findComponent({ name: 'Dialog' }).vm.$emit('confirm');
    await flushPromises();
    expect(CalendarAPI.createEvent).toHaveBeenCalledWith(
      expect.objectContaining({
        attendee_email: undefined,
        send_google_invitation: false,
        include_meet: false,
      })
    );
    await wrapper.vm.open();
    await flushPromises();
    wrapper.getComponent({ name: 'TagInput' }).vm.$emit('add', {
      contact: {
        id: 2,
        name: 'Otro sin correo',
        phone_number: '+593990000088',
      },
    });
    await flushPromises();
    expect(
      wrapper
        .findAllComponents({ name: 'Input' })
        .find(input => input.props('type') === 'email')
        .props('modelValue')
    ).toBe('');
    expect(
      wrapper
        .getComponent('[data-testid="send-google-invitation"]')
        .attributes('disabled')
    ).toBe('true');
    wrapper.unmount();
  });

  it('keeps the newly selected contact when an old notice lookup resolves afterwards', async () => {
    let resolveOld;
    CalendarAPI.getConfirmationTemplate.mockImplementationOnce(
      () =>
        new Promise(resolve => {
          resolveOld = resolve;
        })
    );
    const wrapper = mountModal();
    await wrapper.vm.open({
      defaults: {
        connectionId: 1,
        contactId: 1,
        contactEmail: 'old@example.test',
        contactPhoneNumber: '+593990000099',
      },
    });
    wrapper
      .findAllComponents({ name: 'Button' })
      .find(
        button =>
          button.attributes('aria-label') ===
          'CALENDAR_INVITATION.MODAL.CHANGE_CONTACT'
      )
      .vm.$emit('click');
    await flushPromises();
    wrapper.getComponent({ name: 'TagInput' }).vm.$emit('add', {
      contact: { id: 2, name: 'Nuevo', email: 'new@example.test' },
    });
    await flushPromises();
    resolveOld({
      data: {
        contact: {
          id: 1,
          email: 'old@example.test',
          phone_number: '+593990000099',
        },
        available: true,
        template: { name: 'old', components: [] },
      },
    });
    await flushPromises();
    expect(wrapper.get('[data-testid="appointment-contact"]').text()).toContain(
      'Nuevo'
    );
    expect(
      wrapper.get('[data-testid="appointment-contact"]').text()
    ).not.toContain('old@example.test');
    expect(
      wrapper
        .getComponent('[data-testid="send-whatsapp-template"]')
        .props('disabled')
    ).toBe(true);
    wrapper.unmount();
  });

  it('does not display invitation text as a sent-message history in View', async () => {
    const wrapper = mountModal();
    await wrapper.vm.open({
      event: {
        id: 'view',
        summary: 'Cita',
        connection_id: 1,
        calendar_id: 'cal-1',
        start: '2030-01-15T10:00:00-05:00',
        end: '2030-01-15T10:30:00-05:00',
        contact: { id: 1, email: 'ana@example.test' },
        invitation_text: 'Texto de invitación guardado',
      },
    });
    await flushPromises();
    expect(wrapper.find('[data-testid="appointment-readonly"]').exists()).toBe(
      true
    );
    expect(wrapper.find('[data-testid="readonly-invitation"]').exists()).toBe(
      false
    );
    expect(wrapper.text()).not.toContain('Texto de invitación guardado');
    wrapper.unmount();
  });
  it.each([false, true])(
    'creates with WhatsApp request %s and no status selector',
    async sendToContact => {
      CalendarAPI.createEvent.mockResolvedValue({ data: { payload: {} } });
      const wrapper = mountModal();
      await wrapper.vm.open({
        mode: 'edit',
        defaults: {
          connectionId: '1',
          calendarId: 'cal-1',
          start: '2030-01-15T10:00:00-05:00',
          contactId: 1,
          contactPhoneNumber: '+593990000099',
          conversationId: 9,
          sendToContact,
        },
      });
      await flushPromises();
      expect(wrapper.find('[data-testid="appointment-status"]').exists()).toBe(
        false
      );
      expect(wrapper.findAll('[data-status]')).toHaveLength(0);
      expect(wrapper.get('[data-testid="creation-status"]').text()).toBe(
        sendToContact
          ? 'CALENDAR_INVITATION.MODAL.CREATED_PENDING'
          : 'CALENDAR_INVITATION.MODAL.CREATED_CONFIRMED'
      );
      wrapper
        .findAllComponents({ name: 'Input' })
        .find(
          input => input.props('label') === 'SIDEBAR.CALENDAR_PAGE.MODAL.TITLE'
        )
        .vm.$emit('update:modelValue', 'Consultation');
      await flushPromises();
      wrapper.findComponent({ name: 'Dialog' }).vm.$emit('confirm');
      await flushPromises();
      expect(CalendarAPI.createEvent).toHaveBeenCalledWith(
        expect.objectContaining({
          appointment_status: sendToContact
            ? 'pending_confirmation'
            : 'confirmed',
          send_whatsapp_template: sendToContact,
          send_google_invitation: false,
        })
      );
      expect(CalendarAPI.createEvent.mock.calls[0][0]).not.toHaveProperty(
        'bot_followup_policy'
      );
      wrapper.unmount();
    }
  );

  it('keeps creation pending until both confirmation requests are turned off', async () => {
    const wrapper = mountModal();
    await wrapper.vm.open({
      defaults: {
        connectionId: 1,
        calendarId: 'cal-1',
        contactId: 1,
        contactEmail: 'ana@example.test',
        contactPhoneNumber: '+593990000099',
      },
    });
    await flushPromises();
    const google = wrapper.getComponent(
      '[data-testid="send-google-invitation"]'
    );
    const whatsapp = wrapper.getComponent(
      '[data-testid="send-whatsapp-template"]'
    );
    expect(google.props('modelValue')).toBe(false);
    expect(wrapper.get('[data-testid="creation-status"]').text()).toBe(
      'CALENDAR_INVITATION.MODAL.CREATED_CONFIRMED'
    );
    google.vm.$emit('update:modelValue', true);
    await flushPromises();
    expect(wrapper.get('[data-testid="creation-status"]').text()).toBe(
      'CALENDAR_INVITATION.MODAL.CREATED_PENDING'
    );
    whatsapp.vm.$emit('update:modelValue', true);
    google.vm.$emit('update:modelValue', false);
    await flushPromises();
    expect(wrapper.get('[data-testid="creation-status"]').text()).toBe(
      'CALENDAR_INVITATION.MODAL.CREATED_PENDING'
    );
    whatsapp.vm.$emit('update:modelValue', false);
    await flushPromises();
    expect(wrapper.get('[data-testid="creation-status"]').text()).toBe(
      'CALENDAR_INVITATION.MODAL.CREATED_CONFIRMED'
    );
    wrapper.unmount();
  });

  it('keeps Google content visible while its sending request is off', async () => {
    CalendarAPI.createEvent.mockResolvedValue({ data: { payload: {} } });
    const wrapper = mountModal();
    await wrapper.vm.open({
      defaults: {
        connectionId: 1,
        calendarId: 'cal-1',
        start: '2030-01-15T10:00:00-05:00',
        contactId: 1,
        contactEmail: 'ana@example.test',
      },
    });
    await flushPromises();
    await wrapper
      .get('[data-testid="message-preview-toggle"]')
      .trigger('click');
    expect(wrapper.find('[data-testid="invitation-preview"]').exists()).toBe(
      true
    );
    expect(
      wrapper.get('[data-testid="google-preview-channel"]').classes()
    ).toContain('opacity-50');
    expect(wrapper.text()).toContain('CALENDAR_INVITATION.MODAL.GOOGLE_OFF');
    wrapper
      .getComponent('[data-testid="send-google-invitation"]')
      .vm.$emit('update:modelValue', true);
    await flushPromises();
    expect(wrapper.find('[data-testid="invitation-preview"]').exists()).toBe(
      true
    );
    expect(
      wrapper.get('[data-testid="google-preview-channel"]').classes()
    ).not.toContain('opacity-50');
    wrapper
      .findAllComponents({ name: 'Input' })
      .find(
        input => input.props('label') === 'SIDEBAR.CALENDAR_PAGE.MODAL.TITLE'
      )
      .vm.$emit('update:modelValue', 'Consulta');
    await flushPromises();
    wrapper.findComponent({ name: 'Dialog' }).vm.$emit('confirm');
    await flushPromises();
    expect(CalendarAPI.createEvent).toHaveBeenCalledWith(
      expect.objectContaining({
        appointment_status: 'pending_confirmation',
        send_google_invitation: true,
        send_whatsapp_template: false,
        attendee_email: 'ana@example.test',
      })
    );
    wrapper.unmount();
  });

  it('offers confirmed and pending while keeping cancellation behind its confirmation', async () => {
    const wrapper = mountModal();
    await wrapper.vm.open({
      mode: 'edit',
      event: {
        id: 'existing',
        summary: 'Cita',
        appointment_status: 'pending_confirmation',
        connection_id: 1,
        calendar_id: 'cal-1',
        start: '2030-01-15T10:00:00-05:00',
        end: '2030-01-15T10:30:00-05:00',
      },
    });
    await flushPromises();
    expect(
      wrapper
        .findAll('[data-status]')
        .map(chip => chip.attributes('data-status'))
    ).toEqual(['confirmed', 'pending_confirmation']);
    expect(wrapper.find('[data-testid="creation-status"]').exists()).toBe(
      false
    );
    expect(
      wrapper.find('[data-testid="send-google-invitation"]').exists()
    ).toBe(false);
    wrapper.unmount();
  });

  it('keeps legacy status-only cancellations read-only', async () => {
    const wrapper = mountModal();
    await wrapper.vm.open({
      mode: 'edit',
      event: {
        id: 'cancelled',
        summary: 'Consultation',
        appointment_status: 'cancelled',
        connection_id: 1,
        calendar_id: 'cal-1',
        start: '2030-01-15T10:00:00-05:00',
        end: '2030-01-15T10:30:00-05:00',
      },
      defaults: {},
    });
    await flushPromises();
    expect(
      wrapper.findComponent({ name: 'Dialog' }).props('showConfirmButton')
    ).toBe(false);
    expect(CalendarAPI.lockEvent).not.toHaveBeenCalled();
    wrapper.unmount();
  });
});

it('shows localized status and full date changes in the activity tab without broken text', async () => {
  const wrapper = mountModal();
  await wrapper.vm.open({
    mode: 'edit',
    event: {
      id: 'history',
      summary: 'Consultation',
      appointment_status: 'confirmed',
      connection_id: 1,
      calendar_id: 'cal-1',
      start: '2030-01-15T10:00:00-05:00',
      end: '2030-01-15T10:30:00-05:00',
      activities: [
        {
          id: 1,
          action: 'updated',
          created_at: '2030-01-14T09:00:00-05:00',
          details: {
            start_at: [
              '2030-01-15T10:00:00-05:00',
              '2030-01-16T11:00:00-05:00',
            ],
            appointment_status: ['pending_confirmation', 'confirmed'],
          },
        },
      ],
    },
    defaults: {},
  });
  wrapper
    .findComponent({ name: 'TabBar' })
    .vm.$emit('tabChanged', { value: 'activity' });
  await flushPromises();
  expect(wrapper.text()).toContain('2030');
  expect(wrapper.text()).toContain('10:00');
  expect(wrapper.text()).toContain('11:00');
  expect(wrapper.text()).toContain('\u2192');
  expect(wrapper.text()).toContain(
    'SIDEBAR.CALENDAR_PAGE.STATUS.PENDING_CONFIRMATION'
  );
  expect(wrapper.text()).toContain('SIDEBAR.CALENDAR_PAGE.STATUS.CONFIRMED');
  wrapper.unmount();
});

it('uses a destructive button and a separate confirmation without replacing the editor', async () => {
  const wrapper = mountModal();
  await wrapper.vm.open({
    mode: 'edit',
    event: {
      id: 'e1',
      connection_id: 1,
      calendar_id: 'cal-1',
      summary: 'Cita',
      start: '2030-01-15T10:00:00-05:00',
      end: '2030-01-15T10:30:00-05:00',
    },
  });
  await flushPromises();
  const actions = wrapper.get('footer').findAllComponents({ name: 'Button' });
  expect(actions.map(action => action.props('label'))).toEqual([
    'SIDEBAR.CALENDAR_PAGE.MODAL.DELETE',
    'CITAS_SCREEN.CLOSE',
    'SIDEBAR.CALENDAR_PAGE.MODAL.SAVE',
  ]);
  expect(actions[0].props()).toMatchObject({
    intent: 'destructive',
    variant: null,
  });
  expect(actions.every(action => !action.classes().includes('w-full'))).toBe(
    true
  );
  actions[0].vm.$emit('click');
  await flushPromises();
  expect(wrapper.vm.$.setupState.confirmingDelete).toBe(true);
  expect(
    wrapper
      .get('footer')
      .findAllComponents({ name: 'Button' })
      .map(action => action.props('label'))
  ).toEqual([
    'SIDEBAR.CALENDAR_PAGE.MODAL.DELETE',
    'CITAS_SCREEN.CLOSE',
    'SIDEBAR.CALENDAR_PAGE.MODAL.SAVE',
  ]);
  expect(
    wrapper.find('[data-testid="confirm-cancel-appointment"]').exists()
  ).toBe(true);
  wrapper.unmount();
});

it('keeps all invitation and notice labels available in English and Spanish', () => {
  expect(Object.keys(en.CALENDAR_INVITATION.MODAL)).toEqual(
    Object.keys(es.CALENDAR_INVITATION.MODAL)
  );
  expect(es.CALENDAR_INVITATION.MODAL.NOT_SENT).toBe('No se env\u00eda');
  expect(es.CALENDAR_INVITATION.MODAL.STATUS_NO_NOTICE).toBe(
    'Este estado no env\u00eda plantilla'
  );
});

it('opens existing events as a view without fields or lock and acquires the lock only for Edit', async () => {
  CalendarAPI.lockEvent.mockClear();
  const wrapper = mountModal();
  await wrapper.vm.open({
    event: {
      id: 'view',
      summary: 'Consulta',
      connection_id: 1,
      calendar_id: 'cal-1',
      start: '2030-01-15T10:00:00-05:00',
      end: '2030-01-15T10:30:00-05:00',
    },
  });
  await flushPromises();
  expect(wrapper.find('[data-testid="appointment-readonly"]').exists()).toBe(
    true
  );
  expect(wrapper.findComponent({ name: 'Input' }).exists()).toBe(false);
  expect(wrapper.findComponent({ name: 'TimeField' }).exists()).toBe(false);
  expect(CalendarAPI.lockEvent).not.toHaveBeenCalled();
  wrapper.getComponent('[data-testid="edit-appointment"]').vm.$emit('click');
  await flushPromises();
  expect(CalendarAPI.lockEvent).toHaveBeenCalledWith(
    'view',
    { connection_id: '1', calendar_id: 'cal-1' },
    expect.objectContaining({ signal: expect.anything() })
  );
  expect(wrapper.find('[data-testid="appointment-readonly"]').exists()).toBe(
    false
  );
  expect(wrapper.findComponent({ name: 'Input' }).props('modelValue')).toBe(
    'Consulta'
  );
  expect(CalendarAPI.updateEvent).not.toHaveBeenCalled();
  wrapper.unmount();
});

it('shows a new conversation notice only when WhatsApp is enabled and keeps an open window quiet', async () => {
  CalendarAPI.getConfirmationTemplate.mockResolvedValue({
    data: {
      available: true,
      mode: 'free',
      new_conversation: true,
      template: { name: 'cita_confirmacion', language: 'es', components: [] },
    },
  });
  const wrapper = mountModal();
  await openWithConversation(wrapper);
  expect(wrapper.find('[data-testid="new-conversation"]').exists()).toBe(false);
  wrapper
    .getComponent('[data-testid="send-whatsapp-template"]')
    .vm.$emit('update:modelValue', true);
  await flushPromises();
  expect(wrapper.get('[data-testid="new-conversation"]').text()).toBe(
    'CALENDAR_INVITATION.MODAL.NEW_CONVERSATION'
  );
  expect(wrapper.find('[data-testid="notice-mode"]').exists()).toBe(false);
  wrapper.unmount();
});

it('clears the previous conversation when the contact changes and disables Meet if an entered email is removed', async () => {
  const wrapper = mountModal();
  await openWithConversation(wrapper);
  const state = wrapper.vm.$.setupState;
  state.selectContact({
    id: 2,
    name: 'Another',
    phone_number: '+593990000088',
  });
  await flushPromises();
  expect(state.payload()).toMatchObject({
    contact_id: 2,
    conversation_id: undefined,
  });
  state.inviteEmail = 'another@example.test';
  await flushPromises();
  state.includeMeet = true;
  state.inviteEmail = '';
  await flushPromises();
  expect(state.includeMeet).toBe(false);
  wrapper.unmount();
});

it('keeps View open when another agent holds the edit lock', async () => {
  CalendarAPI.lockEvent.mockRejectedValueOnce({
    response: { status: 423, data: { payload: { name: 'Other agent' } } },
  });
  const wrapper = mountModal();
  await wrapper.vm.open({
    event: {
      id: 'locked',
      connection_id: 1,
      calendar_id: 'cal-1',
      summary: 'Consulta',
      start: '2030-01-15T10:00:00-05:00',
      end: '2030-01-15T10:30:00-05:00',
    },
  });
  wrapper.getComponent('[data-testid="edit-appointment"]').vm.$emit('click');
  await flushPromises();
  expect(wrapper.find('[data-testid="appointment-readonly"]').exists()).toBe(
    true
  );
  expect(wrapper.findComponent({ name: 'Input' }).exists()).toBe(false);
  expect(wrapper.vm.$.setupState.viewing).toBe(true);
  wrapper.unmount();
});

it('uses the authorized cancellation contact when the event summary omits its phone', async () => {
  CalendarAPI.getConfirmationTemplate.mockResolvedValue({
    data: {
      available: true,
      contact: { id: 1, name: 'Ana', phone_number: '+593990001122' },
      template: {
        name: 'cita_cancelacion',
        language: 'es',
        status: 'APPROVED',
        components: [],
      },
    },
  });
  const wrapper = mountModal();
  await wrapper.vm.open({
    event: {
      id: 'event-1',
      summary: 'Consulta',
      connection_id: 1,
      calendar_id: 'cal-1',
      start: '2030-01-15T10:00:00-05:00',
      end: '2030-01-15T10:30:00-05:00',
      contact: { id: 1, name: 'Ana' },
      appointment_status: 'pending_confirmation',
    },
  });
  await flushPromises();
  await wrapper.get('[data-testid="cancel-appointment"]').trigger('click');
  await flushPromises();
  const toggle = wrapper.getComponent('[data-testid="cancel-send-whatsapp"]');
  expect(toggle.vm.$attrs['aria-disabled']).toBe(false);
  toggle.vm.$emit('update:modelValue', true);
  await flushPromises();
  expect(wrapper.find('[data-testid="cancel-message-preview"]').exists()).toBe(
    true
  );
  wrapper.unmount();
});

it('R4-01 keeps cancellation consent visible and disabled when there is no contact', async () => {
  const wrapper = mountModal();
  await wrapper.vm.open({
    event: {
      id: 'no-contact-event',
      connection_id: 1,
      calendar_id: 'cal-1',
      summary: 'Visit',
      start: '2030-01-15T10:00:00-05:00',
      end: '2030-01-15T10:30:00-05:00',
    },
  });
  await flushPromises();
  await wrapper.get('[data-testid="cancel-appointment"]').trigger('click');
  await flushPromises();
  const checkbox = wrapper.getComponent('[data-testid="cancel-send-whatsapp"]');
  expect(checkbox.props('modelValue')).toBe(false);
  expect(checkbox.props('disabled')).toBe(true);
  expect(wrapper.find('[data-testid="cancel-message-preview"]').exists()).toBe(
    true
  );
  expect(wrapper.text()).toContain('CALENDAR_INVITATION.MODAL.NO_CONTACT');
  wrapper.unmount();
});

it('puts the client first and keeps one missing-fields notice next to Create', async () => {
  const wrapper = mountModal();
  await wrapper.vm.open();
  await flushPromises();
  const picker = wrapper.getComponent({ name: 'EventBookingPicker' });
  const availabilityDate = wrapper.vm.$.setupState.availabilityDate;
  picker.vm.$emit('mode', true);
  await flushPromises();
  expect(wrapper.get('[data-testid="appointment-missing"]').exists()).toBe(
    true
  );
  expect(wrapper.find('[data-testid="appointment-notices"]').exists()).toBe(
    false
  );
  expect(wrapper.text()).not.toContain('CALENDAR_INVITATION.MODAL.NO_CONTACT');
  expect(wrapper.html().indexOf('appointment-contact')).toBeLessThan(
    wrapper.html().indexOf('booking-picker')
  );
  wrapper
    .getComponent({ name: 'TagInput' })
    .vm.$emit('add', { contact: { id: 1, name: 'Ana' } });
  picker.vm.$emit('service', 2);
  picker.vm.$emit('selection', {
    start: '2030-01-15T10:00:00-05:00',
    end: '2030-01-15T10:30:00-05:00',
    summary: 'Control',
  });
  await flushPromises();
  expect(wrapper.vm.$.setupState.date).toBe('2030-01-15');
  expect(wrapper.vm.$.setupState.availabilityDate).toBe(availabilityDate);
  expect(wrapper.find('[data-testid="appointment-missing"]').exists()).toBe(
    false
  );
  expect(wrapper.find('[data-testid="appointment-notices"]').exists()).toBe(
    true
  );
  wrapper.unmount();
});

it('creates a missing client through the shared contact form and selects the saved contact', async () => {
  contactStore.dispatch.mockResolvedValueOnce({
    id: 42,
    name: 'Nuevo cliente',
    phone_number: '+593990000077',
  });
  const wrapper = mountModal();
  await wrapper.vm.open();
  await flushPromises();
  const search = wrapper.getComponent({ name: 'TagInput' });
  search.vm.$emit('input', 'Nuevo cliente');
  await flushPromises();
  await search.trigger('keydown', { key: 'Escape' });
  expect(search.props('showDropdown')).toBe(false);
  search.vm.$emit('input', 'Nuevo cliente');
  await flushPromises();
  wrapper
    .findAllComponents({ name: 'Button' })
    .find(
      button =>
        button.props('label') ===
        'CONTACTS_LAYOUT.HEADER.ACTIONS.CONTACT_CREATION.ADD_CONTACT'
    )
    .vm.$emit('click');
  await flushPromises();
  const form = wrapper.getComponent({ name: 'CreateNewContactDialog' });
  expect(form.vm.dialogRef.open).toHaveBeenCalledOnce();
  form.vm.$emit('create', { name: 'Nuevo cliente', manual_creation: true });
  await flushPromises();
  expect(contactStore.dispatch).toHaveBeenCalledWith('contacts/create', {
    name: 'Nuevo cliente',
    manual_creation: true,
  });
  expect(wrapper.get('[data-testid="appointment-contact"]').text()).toContain(
    'Nuevo cliente'
  );
  expect(form.vm.onSuccess).toHaveBeenCalledOnce();
  wrapper.unmount();
});

it('passes the original contact photo URL to Avatar after a menu selection', async () => {
  const contact = {
    id: 77,
    name: 'Ana',
    thumbnail: '/avatar-local.png',
    phone_number: '+593990000077',
  };
  ContactAPI.search.mockResolvedValueOnce({ data: { payload: [contact] } });
  const wrapper = mountModal();
  await wrapper.vm.open();
  await flushPromises();
  const input = wrapper.getComponent({ name: 'TagInput' });
  input.vm.$emit('input', 'Ana');
  await flushPromises();
  const option = input.props('menuItems')[0];
  expect(option.thumbnail).toEqual({ name: 'Ana', src: '/avatar-local.png' });
  input.vm.$emit('add', option);
  await flushPromises();
  expect(wrapper.getComponent({ name: 'Avatar' }).props('src')).toBe(
    '/avatar-local.png'
  );
  wrapper.unmount();
});

it('keeps an appointment from the chat readable without calendar editing access', async () => {
  CalendarAPI.lockEvent.mockClear();
  const wrapper = mountModal();
  await wrapper.vm.open({
    event: {
      id: 'private-calendar',
      summary: 'Consulta',
      connection_id: 1,
      calendar_id: 'cal-1',
      read_only: true,
      start: '2030-01-15T10:00:00-05:00',
      end: '2030-01-15T10:30:00-05:00',
    },
  });
  await flushPromises();
  expect(wrapper.find('[data-testid="appointment-readonly"]').exists()).toBe(
    true
  );
  expect(wrapper.find('[data-testid="edit-appointment"]').exists()).toBe(false);
  expect(CalendarAPI.lockEvent).not.toHaveBeenCalled();
  expect(wrapper.text()).toContain('CALENDAR_SETTINGS.READ_ONLY');
  wrapper.unmount();
});
