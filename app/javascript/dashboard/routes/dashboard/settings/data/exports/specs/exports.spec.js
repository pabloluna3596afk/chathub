import { flushPromises, mount, RouterLinkStub } from '@vue/test-utils';
import { reactive } from 'vue';
import DataExportsAPI from 'dashboard/api/dataExports';
import ExportHistory from '../ExportHistory.vue';
import ConversationExportDialog from '../ConversationExportDialog.vue';
import { conversationExportOptions } from '../conversationOptions';

vi.mock('dashboard/api/dataExports', () => ({
  default: {
    get: vi.fn(),
    show: vi.fn(),
    schema: vi.fn(),
    preview: vi.fn(),
    create: vi.fn(),
    retry: vi.fn(),
    rerun: vi.fn(),
    download: vi.fn(),
  },
}));
vi.mock('vue-i18n', () => ({
  useI18n: () => ({ t: key => key, te: () => false }),
}));
vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));
vi.mock('dashboard/composables/store', () => ({
  useMapGetter: () => ({ value: () => [] }),
}));
const route = reactive({ params: { accountId: '1' } });
const push = vi.fn();
vi.mock('vue-router', () => ({
  useRoute: () => route,
  useRouter: () => ({ push }),
}));

const entry = {
  id: 1,
  name: 'Conversations',
  data_type: 'conversations',
  status: 'processing',
  processed_records: 1,
  total_records: 2,
  created_at: '2026-12-17T12:00:00Z',
  file_format: 'xlsx',
  export_options: { columns: ['display_id'] },
};
const global = {
  stubs: {
    RouterLink: RouterLinkStub,
    SettingsLayout: {
      template: '<div><slot name="header"/><slot name="body"/></div>',
    },
    BaseSettingsHeader: { template: '<header><slot name="actions"/></header>' },
    Dialog: {
      template:
        '<form @submit.prevent="$emit(\'confirm\')"><slot/><button type="submit" data-confirm @click.prevent="$emit(\'confirm\')">Confirm</button></form>',
      methods: { open: vi.fn(), close: vi.fn() },
    },
  },
};

beforeEach(() => {
  vi.useFakeTimers();
  vi.clearAllMocks();
  route.params = { accountId: '1' };
  DataExportsAPI.get.mockResolvedValue({
    data: {
      payload: [entry],
      has_more: false,
      capacity: { limit: 2, in_use: 1 },
    },
  });
  DataExportsAPI.show.mockResolvedValue({ data: entry });
  DataExportsAPI.schema.mockResolvedValue({
    data: {
      columns: ['display_id', 'status', 'metrics:priority'],
      default_columns: ['display_id', 'status'],
    },
  });
});
afterEach(() => {
  vi.useRealTimers();
});

it('sends typed list IDs and preserves list context without mixing advanced filters', () => {
  expect(
    conversationExportOptions({
      appliedFilters: [],
      activeFolder: null,
      listFilters: {
        inbox_id: '12',
        team_id: null,
        status: 'open',
        labels: ['vip'],
      },
      columns: ['display_id'],
      format: 'xlsx',
      history: true,
    })
  ).toEqual({
    data_type: 'conversations',
    list_filters: { inbox_id: 12, status: 'open', labels: ['vip'] },
    columns: ['display_id'],
    export_format: 'xlsx',
    include_message_history: true,
  });
});

it('keeps saved folder filters exclusive of current list filters', () => {
  const payload = [
    { attribute_key: 'status', filter_operator: 'equal_to', values: ['open'] },
  ];
  const options = conversationExportOptions({
    appliedFilters: [],
    activeFolder: { query: { payload } },
    listFilters: { inbox_id: 12 },
    columns: ['display_id'],
    format: 'csv',
    history: false,
  });
  expect(options.payload).toEqual(payload);
  expect(options).not.toHaveProperty('list_filters');
});

it('polls active history, stops on unmount and shows the completed download action', async () => {
  const wrapper = mount(ExportHistory, { global });
  await flushPromises();
  expect(wrapper.text()).toContain('DATA_EXPORTS.STATUS.PROCESSING');
  DataExportsAPI.get.mockResolvedValue({
    data: {
      payload: [{ ...entry, status: 'completed', downloadable: true }],
      has_more: false,
      capacity: { limit: 2, in_use: 0 },
    },
  });
  await vi.advanceTimersByTimeAsync(5000);
  expect(wrapper.text()).toContain('DATA_EXPORTS.DOWNLOAD');
  wrapper.unmount();
  const calls = DataExportsAPI.get.mock.calls.length;
  await vi.advanceTimersByTimeAsync(10000);
  expect(DataExportsAPI.get).toHaveBeenCalledTimes(calls);
});

it('discards the previous account response after an account switch', async () => {
  let resolve;
  DataExportsAPI.get.mockImplementationOnce(
    () =>
      new Promise(done => {
        resolve = done;
      })
  );
  const wrapper = mount(ExportHistory, { global });
  route.params = { accountId: '2' };
  await flushPromises();
  resolve({
    data: {
      payload: [{ ...entry, name: 'Previous account' }],
      has_more: false,
    },
  });
  await flushPromises();
  expect(wrapper.text()).not.toContain('Previous account');
  wrapper.unmount();
});

it('opens a direct export detail using the authorized endpoint', async () => {
  route.params = { accountId: '1', dataExportId: '1' };
  const wrapper = mount(ExportHistory, { global });
  await flushPromises();
  expect(DataExportsAPI.show).toHaveBeenCalledWith(
    '1',
    expect.objectContaining({ signal: expect.any(AbortSignal) })
  );
  expect(DataExportsAPI.get).not.toHaveBeenCalled();
  expect(wrapper.text()).toContain('DATA_EXPORTS.COLUMNS');
  wrapper.unmount();
});

it('shows contact column labels in an export detail instead of API field names', async () => {
  route.params = { accountId: '1', dataExportId: '1' };
  DataExportsAPI.show.mockResolvedValueOnce({
    data: {
      ...entry,
      data_type: 'contacts',
      export_options: { column_names: ['id', 'name', 'document_number'] },
    },
  });
  const wrapper = mount(ExportHistory, { global });
  await flushPromises();
  expect(wrapper.text()).toContain('CONTACTS_LAYOUT.TABLE.COLUMNS.ID');
  expect(wrapper.text()).toContain('CONTACTS_LAYOUT.TABLE.COLUMNS.NAME');
  expect(wrapper.text()).toContain('CONTACTS_LAYOUT.TABLE.COLUMNS.IDENTITY');
  expect(wrapper.text()).not.toContain('document_number');
  wrapper.unmount();
});

it('shows an actionable loading error instead of an empty history after a failed request', async () => {
  DataExportsAPI.get.mockRejectedValueOnce(new Error('network'));
  const wrapper = mount(ExportHistory, { global });
  await flushPromises();
  expect(wrapper.find('[role="alert"]').text()).toContain(
    'DATA_EXPORTS.LOAD_ERROR'
  );
  expect(wrapper.text()).not.toContain('DATA_EXPORTS.EMPTY');
  wrapper.unmount();
});

it('previews the chosen columns and renders message content as text', async () => {
  DataExportsAPI.preview.mockResolvedValue({
    data: { rows: [[1, '<script>alert(1)</script>']] },
  });
  const wrapper = mount(ConversationExportDialog, {
    global,
    attachTo: document.body,
  });
  await wrapper.vm.open();
  const preview = wrapper
    .findAll('button')
    .find(button => button.text() === 'DATA_EXPORTS.PREVIEW');
  await preview.trigger('click');
  await flushPromises();
  expect(DataExportsAPI.preview).toHaveBeenCalledWith(
    expect.objectContaining({
      columns: ['display_id', 'status'],
      include_message_history: false,
    }),
    expect.objectContaining({ signal: expect.any(AbortSignal) })
  );
  expect(wrapper.find('script').exists()).toBe(false);
  expect(wrapper.find('td').text()).toBe('1');
  expect(wrapper.text()).toContain('<script>alert(1)</script>');
  expect(DataExportsAPI.create).not.toHaveBeenCalled();
  await wrapper.setProps({ listFilters: {} });
  await flushPromises();
  expect(wrapper.find('table').exists()).toBe(true);
  await wrapper.setProps({ listFilters: { status: 'open' } });
  await flushPromises();
  expect(wrapper.find('table').exists()).toBe(false);
  wrapper.unmount();
});

it('leaves capacity errors visible in the dialog without navigating away', async () => {
  DataExportsAPI.create.mockRejectedValueOnce({ response: { status: 409 } });
  const wrapper = mount(ConversationExportDialog, { global });
  await wrapper.vm.open();
  await wrapper.find('[data-confirm]').trigger('click');
  await flushPromises();
  expect(wrapper.find('[role="alert"]').text()).toBe(
    'DATA_EXPORTS.CAPACITY_FULL'
  );
  expect(push).not.toHaveBeenCalled();
  wrapper.unmount();
});

it('submits the selected history, format and additional column before opening its detail', async () => {
  DataExportsAPI.create.mockResolvedValueOnce({ data: { id: 42 } });
  const wrapper = mount(ConversationExportDialog, { global });
  await wrapper.vm.open();
  await wrapper.find('input[value="csv"]').setValue(true);
  await wrapper.findAll('input[type="checkbox"]').at(0).setValue(true);
  await wrapper.find('input[value="metrics:priority"]').setValue(true);
  await wrapper.find('[data-confirm]').trigger('click');
  await flushPromises();
  expect(DataExportsAPI.create).toHaveBeenCalledWith(
    expect.objectContaining({
      export_format: 'csv',
      include_message_history: true,
      columns: ['display_id', 'status', 'metrics:priority'],
    })
  );
  expect(push).toHaveBeenCalledWith({
    name: 'settings_data_export_show',
    params: { accountId: '1', dataExportId: 42 },
  });
  wrapper.unmount();
});

it('retries an eligible entry and opens the same history record', async () => {
  DataExportsAPI.get.mockResolvedValueOnce({
    data: {
      payload: [{ ...entry, status: 'failed', can_retry: true }],
      has_more: false,
    },
  });
  DataExportsAPI.retry.mockResolvedValueOnce({ data: { id: entry.id } });
  const wrapper = mount(ExportHistory, { global });
  await flushPromises();
  await wrapper
    .findAll('button')
    .find(button => button.text() === 'DATA_EXPORTS.RETRY')
    .trigger('click');
  await flushPromises();
  expect(DataExportsAPI.retry).toHaveBeenCalledWith(entry.id);
  expect(push).toHaveBeenCalledWith({
    name: 'settings_data_export_show',
    params: { accountId: '1', dataExportId: entry.id },
  });
  wrapper.unmount();
});
