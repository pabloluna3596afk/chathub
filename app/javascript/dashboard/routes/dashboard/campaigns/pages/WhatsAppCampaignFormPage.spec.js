const mocks = vi.hoisted(() => ({
  dispatch: vi.fn(),
  health: vi.fn(),
  preview: vi.fn(),
  replace: vi.fn(),
  route: { params: {} },
  getters: {},
  counter: {},
}));

vi.mock('dashboard/composables/useAccount', () => ({
  useAccount: () => ({
    currentAccount: {
      value: { calendar_timezone: 'America/Guayaquil', locale: 'en' },
    },
  }),
}));
vi.mock('dashboard/components-next/dialog/Dialog.vue', () => ({
  default: { template: '<div />' },
}));
vi.mock(
  'dashboard/components-next/Campaigns/WhatsAppCampaign/AudienceFields.vue',
  () => ({
    default: { name: 'AudienceFields', emits: ['retry'], template: '<div />' },
  })
);
vi.mock(
  'dashboard/components-next/Campaigns/WhatsAppCampaign/TemplateFields.vue',
  () => ({ default: { template: '<div />' } })
);
vi.mock(
  'dashboard/components-next/Campaigns/WhatsAppCampaign/SchedulePopover.vue',
  () => ({ default: { props: ['intent', 'isDisabled'], template: '<div />' } })
);
vi.mock('dashboard/api/campaigns', () => ({
  default: { previewAudience: (...args) => mocks.preview(...args) },
}));
vi.mock('dashboard/composables/useCampaignAudienceCount', () => ({
  useCampaignAudienceCount: () => mocks.counter,
}));
import { flushPromises, shallowMount } from '@vue/test-utils';
import { nextTick, reactive, ref } from 'vue';
import WhatsAppCampaignFormPage from './WhatsAppCampaignFormPage.vue';
vi.mock('dashboard/composables/store', () => ({
  useStore: () => ({ dispatch: mocks.dispatch }),
  useMapGetter: key => mocks.getters[key],
}));
vi.mock('dashboard/composables', () => ({
  useAlert: vi.fn(),
  useTrack: vi.fn(),
}));
vi.mock('dashboard/api/inboxHealth', () => ({
  default: { getHealthStatus: mocks.health },
}));
vi.mock('vue-router', () => ({
  useRoute: () => mocks.route,
  useRouter: () => ({ push: vi.fn(), replace: mocks.replace }),
  onBeforeRouteLeave: vi.fn(),
  onBeforeRouteUpdate: vi.fn(),
}));
vi.mock('vue-i18n', () => ({
  useI18n: () => ({ t: key => key, te: () => false, locale: ref('en') }),
}));

const template = {
  name: 'greeting',
  language: 'en',
  category: 'UTILITY',
  components: [{ type: 'BODY', text: 'Hello {{1}}' }],
};
const wait = milliseconds =>
  new Promise(resolve => {
    setTimeout(resolve, milliseconds);
  });

describe('WhatsAppCampaignFormPage', () => {
  beforeEach(() => {
    mocks.route = reactive({
      name: 'campaigns_whatsapp_edit',
      params: { campaignId: 1 },
    });
    mocks.getters = {
      'campaigns/getWhatsAppCampaigns': ref([
        {
          id: 1,
          title: 'Original',
          inbox: { id: 1 },
          campaign_status: 'active',
          scheduled_at: 2000000000,
          audience: [{ type: 'Label', id: 2 }],
          template_params: {
            name: 'greeting',
            language: 'en',
            processed_params: { body: { 1: 'Jamie' } },
          },
        },
      ]),
      'labels/getLabels': ref([]),
      'inboxes/getWhatsAppInboxes': ref([{ id: 1 }]),
      'inboxes/getFilteredWhatsAppTemplates': ref(() => [template]),
      'campaigns/getUIFlags': ref({}),
    };
    mocks.health.mockResolvedValue({ data: {} });
    mocks.preview.mockReset();
    mocks.counter = {
      result: ref(null),
      summary: ref(null),
      isCounting: ref(false),
      hasError: ref(false),
      setInput: vi.fn(),
      retry: vi.fn(),
    };
    mocks.dispatch.mockResolvedValue({});
  });

  it('restores the saved campaign when leaving with discard and reopening the cached form', async () => {
    const wrapper = shallowMount(WhatsAppCampaignFormPage);
    wrapper.vm.state.title = 'Discard this';
    wrapper.vm.state.processedParams.body[1] = 'Discard this too';
    expect(wrapper.vm.hasUnsavedChanges).toBe(true);
    wrapper.findComponent({ name: 'UnsavedChangesGuard' }).vm.$emit('discard');
    await nextTick();
    mocks.route.name = 'campaigns_whatsapp_index';
    mocks.route.params = {};
    await nextTick();
    mocks.route.name = 'campaigns_whatsapp_edit';
    mocks.route.params = { campaignId: 1 };
    await nextTick();
    expect(wrapper.vm.state.title).toBe('Original');
    expect(wrapper.vm.state.processedParams.body[1]).toBe('Jamie');
    expect(wrapper.vm.hasUnsavedChanges).toBe(false);
    wrapper.unmount();
  });

  it('selects the only inbox when it arrives after the new form opens without making it dirty', async () => {
    mocks.route.params = {};
    mocks.route.name = 'campaigns_whatsapp_new';
    mocks.getters['inboxes/getWhatsAppInboxes'].value = [];
    const wrapper = shallowMount(WhatsAppCampaignFormPage);
    expect(wrapper.vm.state.inboxId).toBe(null);
    mocks.getters['inboxes/getWhatsAppInboxes'].value = [{ id: 8 }];
    await nextTick();
    expect(wrapper.vm.state.inboxId).toBe(8);
    expect(wrapper.vm.hasUnsavedChanges).toBe(false);
    wrapper.unmount();
  });

  it('leaves the inbox choice empty when there is more than one', () => {
    mocks.route.params = {};
    mocks.route.name = 'campaigns_whatsapp_new';
    mocks.getters['inboxes/getWhatsAppInboxes'].value = [{ id: 1 }, { id: 2 }];
    const wrapper = shallowMount(WhatsAppCampaignFormPage);
    expect(wrapper.vm.state.inboxId).toBe(null);
    wrapper.unmount();
  });

  it('starts creation clean despite the generated color', () => {
    mocks.route.params = {};
    mocks.route.name = 'campaigns_whatsapp_new';
    const wrapper = shallowMount(WhatsAppCampaignFormPage);
    expect(wrapper.vm.hasUnsavedChanges).toBe(false);
    expect(wrapper.vm.canSaveDraft).toBe(false);
    expect(
      wrapper.findComponent({ name: 'SchedulePopover' }).props()
    ).toMatchObject({
      intent: 'primary',
      isDisabled: true,
    });
    wrapper.unmount();
  });

  it('does not list the date as a missing field before opening the schedule picker', () => {
    const wrapper = shallowMount(WhatsAppCampaignFormPage);
    wrapper.vm.state.scheduledAt = '';
    expect(wrapper.vm.missingFields).not.toContain('MISSING_DATE');
    wrapper.unmount();
  });

  it('shows draft saving only after a change with a title and inbox', async () => {
    mocks.getters['campaigns/getWhatsAppCampaigns'].value[0].campaign_status =
      'draft';
    const wrapper = shallowMount(WhatsAppCampaignFormPage);
    expect(wrapper.vm.canSaveDraft).toBe(false);
    expect(
      wrapper.findComponent({ name: 'SchedulePopover' }).props('intent')
    ).toBe('primary');
    wrapper.vm.state.title = 'Changed';
    expect(wrapper.vm.canSaveDraft).toBe(true);
    wrapper.vm.state.title = '   ';
    expect(wrapper.vm.canSaveDraft).toBe(false);
    wrapper.vm.handleDiscard();
    wrapper.vm.state.title = 'Draft saved';
    await wrapper.vm.handleSaveDraft();
    expect(mocks.dispatch).toHaveBeenCalledWith('campaigns/update', {
      id: 1,
      title: 'Draft saved',
    });
    expect(wrapper.vm.hasUnsavedChanges).toBe(false);
    wrapper.unmount();
  });

  it.each([
    [{ title: 'Changed' }, { title: 'Changed' }],
    [
      { scheduledAt: '2035-01-02T12:00' },
      { scheduled_at: new Date('2035-01-02T12:00:00-05:00').toISOString() },
    ],
    [
      {
        title: 'Changed',
        color: '#123456',
        audienceIds: [3],
        scheduledAt: '2035-01-02T12:00',
      },
      {
        title: 'Changed',
        color: '#123456',
        audience: [{ id: 3, type: 'Label' }],
        scheduled_at: new Date('2035-01-02T12:00:00-05:00').toISOString(),
      },
    ],
  ])(
    'saves all and only changed fields in one request: %j',
    async (changes, payload) => {
      const wrapper = shallowMount(WhatsAppCampaignFormPage);
      Object.assign(wrapper.vm.state, changes);
      await wrapper.vm.handleSave();
      expect(mocks.dispatch).toHaveBeenCalledTimes(1);
      expect(mocks.dispatch).toHaveBeenCalledWith('campaigns/update', {
        id: 1,
        ...payload,
      });
      expect(wrapper.vm.hasUnsavedChanges).toBe(false);
      expect(
        wrapper
          .findComponent({ name: 'UnsavedChangesGuard' })
          .props('hasUnsavedChanges')
      ).toBe(false);
      wrapper.unmount();
    }
  );

  it('discards every field including nested parameters and the date', () => {
    const wrapper = shallowMount(WhatsAppCampaignFormPage);
    const original = JSON.parse(JSON.stringify(wrapper.vm.state));
    wrapper.vm.state.title = 'Changed';
    wrapper.vm.state.color = '#123456';
    wrapper.vm.state.audienceIds = [];
    wrapper.vm.state.processedParams.body[1] = 'Changed';
    wrapper.vm.state.scheduledAt = '2035-01-02T12:00';
    wrapper.vm.handleDiscard();
    expect(wrapper.vm.state).toEqual(original);
    expect(wrapper.vm.hasUnsavedChanges).toBe(false);
    wrapper.unmount();
  });

  it('retains edits and the leave guard after a server error', async () => {
    mocks.dispatch.mockRejectedValue(new Error('server'));
    const wrapper = shallowMount(WhatsAppCampaignFormPage);
    wrapper.vm.state.title = 'Keep me';
    await wrapper.vm.handleSave();
    expect(wrapper.vm.state.title).toBe('Keep me');
    expect(wrapper.vm.hasUnsavedChanges).toBe(true);
    expect(
      wrapper
        .findComponent({ name: 'UnsavedChangesGuard' })
        .props('hasUnsavedChanges')
    ).toBe(true);
    const labels = wrapper
      .findAllComponents({ name: 'Button' })
      .map(button => button.props('label'));
    expect(labels).toContain('CAMPAIGN.WHATSAPP.FORM.DISCARD');
    expect(labels).toContain('CAMPAIGN.WHATSAPP.FORM.SAVE');
    wrapper.unmount();
  });

  it.each([
    { audienceIds: [] },
    { scheduledAt: '2020-01-01T12:00' },
    { scheduledAt: '' },
    { processedParams: { body: { 1: '' } } },
    { title: '  ' },
  ])('blocks invalid scheduled campaigns: %j', async changes => {
    const wrapper = shallowMount(WhatsAppCampaignFormPage);
    Object.assign(wrapper.vm.state, changes);
    await nextTick();
    expect(wrapper.vm.canSave).toBe(false);
    const save = wrapper
      .findAllComponents({ name: 'Button' })
      .find(button => button.props('label') === 'CAMPAIGN.WHATSAPP.FORM.SAVE');
    expect(save.attributes('disabled')).toBe('true');
    wrapper.unmount();
  });

  it('clears changes before leaving after creating or scheduling', async () => {
    mocks.route.params = {};
    mocks.route.name = 'campaigns_whatsapp_new';
    const wrapper = shallowMount(WhatsAppCampaignFormPage);
    wrapper.vm.state.title = 'New';
    wrapper.vm.state.inboxId = 1;
    await nextTick();
    await wrapper.vm.handleCreate('2035-01-02T12:00:00Z');
    expect(wrapper.vm.hasUnsavedChanges).toBe(false);
    expect(
      wrapper
        .findComponent({ name: 'UnsavedChangesGuard' })
        .props('hasUnsavedChanges')
    ).toBe(false);
    wrapper.unmount();
  });

  it('keeps a date selected before saving a draft out of the saved baseline', async () => {
    const record = mocks.getters['campaigns/getWhatsAppCampaigns'].value[0];
    record.campaign_status = 'draft';
    record.scheduled_at = null;
    const wrapper = shallowMount(WhatsAppCampaignFormPage);
    wrapper.vm.state.title = 'Saved draft';
    wrapper.vm.state.scheduledAt = '2035-01-02T12:00';
    await wrapper.vm.handleSaveDraft();
    expect(wrapper.vm.state.scheduledAt).toBe('');
    wrapper.vm.state.scheduledAt = '2035-01-02T12:00';
    await wrapper.vm.handleSchedule();
    expect(mocks.dispatch).toHaveBeenLastCalledWith('campaigns/update', {
      id: 1,
      campaign_status: 'active',
      scheduled_at: new Date('2035-01-02T12:00:00-05:00').toISOString(),
    });
    wrapper.unmount();
  });

  it('hydrates and selects templates without provider IDs', () => {
    const wrapper = shallowMount(WhatsAppCampaignFormPage);
    expect(wrapper.vm.selectedTemplate).toEqual(template);
    expect(wrapper.vm.isTemplateComplete).toBe(true);
    wrapper.unmount();
  });

  it.each([
    ['labels', { audienceIds: [3] }],
    ['inbox', { inboxId: 2 }],
    ['template', { templateId: 'other' }],
  ])(
    'clears the previous contact after a failed sample for a changed %s',
    async (_field, changes) => {
      mocks.preview
        .mockResolvedValueOnce({
          data: { template_preview: { contact: { name: 'Previous contact' } } },
        })
        .mockRejectedValueOnce(new Error('unavailable'));
      const wrapper = shallowMount(WhatsAppCampaignFormPage);
      await wait(100);
      await flushPromises();
      expect(
        wrapper.findComponent({ name: 'MessagePreviewCard' }).props('contact')
      ).toEqual({ name: 'Previous contact' });

      Object.assign(wrapper.vm.state, changes);
      await wait(100);
      await flushPromises();

      const preview = wrapper.findComponent({ name: 'MessagePreviewCard' });
      expect(preview.props('contact')).toBeFalsy();
      expect(preview.props('hasError')).toBe(true);
      wrapper.unmount();
    }
  );

  it('keeps the previous contact after a sample failure when only text changes', async () => {
    mocks.preview
      .mockResolvedValueOnce({
        data: { template_preview: { contact: { name: 'Previous contact' } } },
      })
      .mockRejectedValueOnce(new Error('unavailable'));
    const wrapper = shallowMount(WhatsAppCampaignFormPage);
    await wait(100);
    await flushPromises();

    wrapper.vm.state.processedParams.body[1] = 'Updated text';
    await wait(100);
    await flushPromises();

    expect(
      wrapper.findComponent({ name: 'MessagePreviewCard' }).props('contact')
    ).toEqual({ name: 'Previous contact' });
    wrapper.unmount();
  });

  it('recovers the preview when retry succeeds after a changed audience failed', async () => {
    mocks.preview
      .mockResolvedValueOnce({
        data: { template_preview: { contact: { name: 'Previous contact' } } },
      })
      .mockRejectedValueOnce(new Error('unavailable'))
      .mockResolvedValueOnce({
        data: { template_preview: { contact: { name: 'Current contact' } } },
      });
    const wrapper = shallowMount(WhatsAppCampaignFormPage);
    await wait(100);
    await flushPromises();
    wrapper.vm.state.audienceIds = [3];
    await wait(100);
    await flushPromises();

    wrapper.vm.$.setupState.retryAudience();
    await wait(100);
    await flushPromises();

    expect(
      wrapper.findComponent({ name: 'MessagePreviewCard' }).props('contact')
    ).toEqual({ name: 'Current contact' });
    wrapper.unmount();
  });

  it('keeps edits made during a save dirty and discards to the submitted values', async () => {
    let finish;
    mocks.dispatch.mockReturnValue(
      new Promise(resolve => {
        finish = resolve;
      })
    );
    const wrapper = shallowMount(WhatsAppCampaignFormPage);
    wrapper.vm.state.title = 'Submitted';
    const saving = wrapper.vm.handleSave();
    wrapper.vm.state.title = 'Edited while saving';
    finish();
    await saving;
    expect(wrapper.vm.hasUnsavedChanges).toBe(true);
    wrapper.vm.handleDiscard();
    expect(wrapper.vm.state.title).toBe('Submitted');
    wrapper.unmount();
  });

  it('does not mark a newer schedule as saved', async () => {
    let finish;
    mocks.dispatch.mockReturnValue(
      new Promise(resolve => {
        finish = resolve;
      })
    );
    const wrapper = shallowMount(WhatsAppCampaignFormPage);
    wrapper.vm.state.scheduledAt = '2035-01-01T12:00';
    const saving = wrapper.vm.handleSave();
    wrapper.vm.state.scheduledAt = '2035-01-02T12:00';
    finish();
    await saving;
    expect(wrapper.vm.hasUnsavedChanges).toBe(true);
    wrapper.vm.handleDiscard();
    expect(wrapper.vm.state.scheduledAt).toBe('2035-01-01T12:00');
    wrapper.unmount();
  });

  it('ignores an earlier inbox health response after changing inbox', async () => {
    let finishFirst;
    mocks.health.mockImplementationOnce(
      () =>
        new Promise(resolve => {
          finishFirst = resolve;
        })
    );
    mocks.health.mockResolvedValueOnce({ data: { quality_rating: 'GREEN' } });
    const wrapper = shallowMount(WhatsAppCampaignFormPage);
    wrapper.vm.state.inboxId = 2;
    await nextTick();
    await flushPromises();
    finishFirst({ data: { quality_rating: 'RED' } });
    await flushPromises();
    expect(wrapper.vm.healthData).toEqual({ quality_rating: 'GREEN' });
    expect(mocks.health.mock.calls[0][1].signal.aborted).toBe(true);
    wrapper.unmount();
  });

  it.each(['processing', 'completed'])(
    'redirects direct edits of %s campaigns',
    status => {
      mocks.getters['campaigns/getWhatsAppCampaigns'].value[0].campaign_status =
        status;
      const wrapper = shallowMount(WhatsAppCampaignFormPage);
      expect(mocks.replace).toHaveBeenCalledWith({
        name: 'campaigns_whatsapp_index',
      });
      wrapper.unmount();
    }
  );

  it('disables saving a malformed or non-HTTP media URL', () => {
    const wrapper = shallowMount(WhatsAppCampaignFormPage);
    wrapper.vm.state.processedParams.header = { media_url: 'not a url' };
    expect(wrapper.vm.isTemplateComplete).toBe(false);
    wrapper.vm.state.processedParams.header.media_url =
      'ftp://example.com/image.jpg';
    expect(wrapper.vm.isTemplateComplete).toBe(false);
    wrapper.vm.state.processedParams.header.media_url =
      'https://example.com/image.jpg';
    expect(wrapper.vm.isTemplateComplete).toBe(true);
    wrapper.unmount();
  });
  it('clears template values when selecting a different inbox for a new campaign', async () => {
    mocks.route.params = {};
    const wrapper = shallowMount(WhatsAppCampaignFormPage);
    wrapper.vm.state.inboxId = 1;
    await nextTick();
    wrapper.vm.state.templateId = 'greeting:en';
    wrapper.vm.state.processedParams = { body: { 1: 'Old value' } };
    wrapper.vm.state.inboxId = 2;
    await nextTick();
    expect(wrapper.vm.state.templateId).toBeNull();
    expect(wrapper.vm.state.processedParams).toEqual({});
    wrapper.unmount();
  });
  it.each([{ 1: 'Jamie' }, ['Jamie']])(
    'hydrates legacy body parameters %j',
    params => {
      mocks.getters[
        'campaigns/getWhatsAppCampaigns'
      ].value[0].template_params.processed_params = params;
      const wrapper = shallowMount(WhatsAppCampaignFormPage);
      expect(wrapper.vm.state.processedParams).toEqual({
        body: { 1: 'Jamie' },
      });
      expect(wrapper.vm.templatePayload.message).toBe('Hello Jamie');
      expect(wrapper.vm.hasUnsavedChanges).toBe(false);
      wrapper.unmount();
    }
  );

  it('shows missing body inputs instead of treating them as complete', () => {
    mocks.getters[
      'campaigns/getWhatsAppCampaigns'
    ].value[0].template_params.processed_params = {};
    const wrapper = shallowMount(WhatsAppCampaignFormPage);
    expect(wrapper.vm.state.processedParams).toEqual({ body: { 1: '' } });
    expect(wrapper.vm.isTemplateComplete).toBe(false);
    wrapper.unmount();
  });
  it('waits for campaign loading before redirecting an unavailable edit URL', async () => {
    mocks.getters['campaigns/getWhatsAppCampaigns'].value = [];
    mocks.getters['campaigns/getUIFlags'].value = {
      isFetching: true,
      hasFetched: false,
    };
    const wrapper = shallowMount(WhatsAppCampaignFormPage);
    expect(mocks.replace).not.toHaveBeenCalled();
    mocks.getters['campaigns/getUIFlags'].value = {
      isFetching: false,
      hasFetched: true,
    };
    await nextTick();
    expect(mocks.replace).toHaveBeenCalledWith({
      name: 'campaigns_whatsapp_index',
    });
    wrapper.unmount();
  });
  it('requires dynamic button values even when the body has no variables', () => {
    mocks.getters['inboxes/getFilteredWhatsAppTemplates'].value = () => [
      {
        ...template,
        components: [
          { type: 'BODY', text: 'Your offer' },
          {
            type: 'BUTTONS',
            buttons: [
              { type: 'QUICK_REPLY', text: 'Thanks' },
              { type: 'COPY_CODE' },
            ],
          },
        ],
      },
    ];
    mocks.getters[
      'campaigns/getWhatsAppCampaigns'
    ].value[0].template_params.processed_params = {
      buttons: [null, { type: 'copy_code', parameter: '' }],
    };
    const wrapper = shallowMount(WhatsAppCampaignFormPage);
    expect(wrapper.vm.isTemplateComplete).toBe(false);
    wrapper.vm.state.processedParams.buttons[1].parameter = 'WELCOME';
    expect(wrapper.vm.isTemplateComplete).toBe(true);
    wrapper.unmount();
  });
  it.each(['body', 'header', 'buttons'])(
    'hydrates a legacy variable named %s',
    name => {
      mocks.getters['inboxes/getFilteredWhatsAppTemplates'].value = () => [
        {
          ...template,
          components: [{ type: 'BODY', text: `Hello {{${name}}}` }],
        },
      ];
      mocks.getters[
        'campaigns/getWhatsAppCampaigns'
      ].value[0].template_params.processed_params = { [name]: 'Jamie' };
      const wrapper = shallowMount(WhatsAppCampaignFormPage);
      expect(wrapper.vm.state.processedParams.body[name]).toBe('Jamie');
      expect(wrapper.vm.templatePayload.message).toBe('Hello Jamie');
      wrapper.unmount();
    }
  );

  it('does not redirect from a cached edit page after navigating to analytics', async () => {
    const wrapper = shallowMount(WhatsAppCampaignFormPage);
    mocks.route.name = 'campaigns_whatsapp_analytics';
    mocks.getters['campaigns/getWhatsAppCampaigns'].value[0].campaign_status =
      'processing';
    await nextTick();
    expect(mocks.replace).not.toHaveBeenCalled();
    mocks.route.name = 'campaigns_whatsapp_edit';
    await nextTick();
    expect(mocks.replace).toHaveBeenCalledWith({
      name: 'campaigns_whatsapp_index',
    });
    wrapper.unmount();
  });
  it('keeps the campaign color and saves an incomplete template as a draft', async () => {
    mocks.route.params = {};
    mocks.route.name = 'campaigns_whatsapp_new';
    const wrapper = shallowMount(WhatsAppCampaignFormPage);
    Object.assign(wrapper.vm.state, {
      title: 'Draft',
      inboxId: 1,
      color: '#e67e22',
    });
    await nextTick();
    await wrapper.vm.handleSaveDraft();
    expect(mocks.dispatch).toHaveBeenCalledWith(
      'campaigns/create',
      expect.objectContaining({
        title: 'Draft',
        inbox_id: 1,
        color: '#e67e22',
        campaign_status: 'draft',
        scheduled_at: null,
      })
    );
    wrapper.unmount();
  });

  it('hydrates a draft without a schedule and activates it with its saved color and template', async () => {
    const record = mocks.getters['campaigns/getWhatsAppCampaigns'].value[0];
    Object.assign(record, {
      campaign_status: 'draft',
      scheduled_at: null,
      color: '#e67e22',
    });
    const wrapper = shallowMount(WhatsAppCampaignFormPage);
    expect(wrapper.vm.state.scheduledAt).toBe('');
    wrapper.vm.state.scheduledAt = '2030-12-30T10:00';
    await wrapper.vm.handleSchedule();
    expect(mocks.dispatch).toHaveBeenCalledWith(
      'campaigns/update',
      expect.objectContaining({
        id: 1,
        campaign_status: 'active',
        scheduled_at: new Date('2030-12-30T10:00:00-05:00').toISOString(),
      })
    );
    wrapper.unmount();
  });
  it('retries failed account health without clearing campaign fields', async () => {
    mocks.health.mockClear();
    mocks.health.mockRejectedValueOnce(new Error('authorization'));
    const wrapper = shallowMount(WhatsAppCampaignFormPage);
    await flushPromises();
    const card = wrapper.findComponent({ name: 'AccountInformationCard' });
    expect(card.props('hasInbox')).toBe(true);
    expect(card.props('hasError')).toBe(true);
    const originalState = JSON.stringify(wrapper.vm.state);
    mocks.health.mockResolvedValueOnce({
      data: { messaging_limit_tier: 'TIER_1K' },
    });
    card.vm.$emit('retry');
    await flushPromises();
    expect(mocks.health).toHaveBeenCalledTimes(2);
    expect(card.props('hasError')).toBe(false);
    expect(card.props('healthData')).toEqual({
      messaging_limit_tier: 'TIER_1K',
    });
    expect(JSON.stringify(wrapper.vm.state)).toBe(originalState);
    wrapper.unmount();
  });
});
