require 'rails_helper'

RSpec.describe Api::V1::Accounts::DataExportsController, type: :controller do
  routes { ActionDispatch::Routing::RouteSet.new }

  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:options) { { data_type: 'conversations', columns: %w[display_id status], include_message_history: false, export_format: 'xlsx' } }
  let(:export) do
    DataExports::CreationService.new(account: account, initiated_by: admin, options: options, type: 'conversations').perform
  end

  before do
    routes.draw do
      scope '/api/v1/accounts/:account_id', module: 'api/v1/accounts' do
        resources :data_exports, only: [:index, :show, :create] do
          get :schema, on: :collection
          post :preview, on: :collection
          member do
            post :retry
            post :rerun
            get :download
          end
        end
      end
    end
    request.headers['api_access_token'] = admin.access_token.token
    account.enable_features!('customer_data_export', 'api_and_webhooks')
  end

  it 'creates a validated XLSX request and hides internal options and run identifiers' do
    post :create, params: options.merge(account_id: account.id), as: :json
    expect(response).to have_http_status(:accepted)
    entry = account.data_exports.sole
    expect(entry.export_options).to include('schema_version' => 1, 'export_format' => 'xlsx')
    expect(response.parsed_body).to include('file_format' => 'xlsx', 'downloadable' => false)
    expect(response.parsed_body).not_to have_key('active_run_id')
    expect(response.parsed_body.fetch('export_options')).not_to have_key('required_features')
  end

  it 'rejects unsupported and incorrectly typed options before admission' do
    post :create, params: options.merge(account_id: account.id, include_message_history: 'false'), as: :json
    expect(response).to have_http_status(:unprocessable_entity)
    expect(account.data_exports).to be_empty
  end

  it 'rejects semantically invalid advanced filters before queuing a job' do
    payload = [{ attribute_key: 'missing_attribute', filter_operator: 'equal_to', values: ['value'] }]
    post :create, params: options.merge(account_id: account.id, payload: payload), as: :json
    expect(response).to have_http_status(:unprocessable_entity)
    expect(account.data_exports).to be_empty
  end

  it 'provides allowed columns and keeps optional measurements outside the default selection' do
    get :schema, params: { account_id: account.id }
    expect(response).to have_http_status(:ok)
    expect(response.parsed_body.fetch('columns')).to include('contact_document_number', 'metrics:first_response_time_seconds')
    expect(response.parsed_body.fetch('default_columns')).not_to include('metrics:first_response_time_seconds')
  end

  it 'previews only the selected account and columns using the actual selection' do
    conversation = create(:conversation, account: account)
    create(:conversation)
    post :preview, params: options.merge(account_id: account.id), as: :json
    expect(response).to have_http_status(:ok)
    expect(response.parsed_body).to include('columns' => %w[display_id status], 'rows' => [[conversation.display_id, 'open']],
                                            'file_format' => 'xlsx')
  end

  it 'keeps another administrator’s exports outside history and denies direct access' do
    other = create(:user, account: account, role: :administrator)
    entry = export
    request.headers['api_access_token'] = other.access_token.token
    get :index, params: { account_id: account.id }
    expect(response.parsed_body.fetch('payload')).to be_empty
    get :show, params: { account_id: account.id, id: entry.id }
    expect(response).to have_http_status(:unauthorized)
  end

  it 'returns a shared capacity conflict without exposing another requester’s history' do
    other = create(:user, account: account, role: :administrator)
    2.times { DataExports::Admission.new(account).create!(requester: other, type: 'contacts', options: { column_names: ['name'] }) }
    post :create, params: options.merge(account_id: account.id), as: :json
    expect(response).to have_http_status(:conflict)
    expect(response.parsed_body).to include('code' => 'export_limit_reached', 'capacity' => { 'limit' => 2, 'in_use' => 2 }, 'payload' => [])
  end

  it 'revalidates stored options when repeating a finished conversation export' do
    export.update!(status: :completed, completed_at: Time.current)
    post :rerun, params: { account_id: account.id, id: export.id }, as: :json
    expect(response).to have_http_status(:accepted)
    expect(account.data_exports.count).to eq(2)
    expect(account.data_exports.last.export_options).to eq(export.export_options)
  end

  it 'rejects malformed history cursors' do
    get :index, params: { account_id: account.id, before_id: '1.5' }
    expect(response).to have_http_status(:unprocessable_entity)
  end

  it 'downloads an owned completed private file and refuses it after retention' do
    export.export_file.attach(io: StringIO.new('data'), filename: 'conversations.csv', content_type: 'text/csv')
    export.update!(status: :completed, completed_at: Time.current)
    get :download, params: { account_id: account.id, id: export.id }
    expect(response).to have_http_status(:ok)
    expect(response.parsed_body.fetch('download_url')).to include("/data_exports/#{export.id}/file?token=")
    export.update!(completed_at: 31.days.ago)
    get :download, params: { account_id: account.id, id: export.id }
    expect(response).to have_http_status(:not_found)
  end

  it 'rejects another account’s export identifier before retrying it' do
    entry = export
    other_account = create(:account)
    create(:account_user, user: admin, account: other_account, role: :administrator)
    other_account.enable_features!('customer_data_export', 'api_and_webhooks')
    post :retry, params: { account_id: other_account.id, id: entry.id }, as: :json
    expect(response).to have_http_status(:not_found)
    expect(entry.reload).to be_pending
  end

  it 'revokes API access when the download feature is disabled' do
    entry = export
    account.disable_features!('customer_data_export')
    get :show, params: { account_id: account.id, id: entry.id }
    expect(response).to have_http_status(:unauthorized)
  end
end
