require 'rails_helper'

RSpec.describe 'Captain protected portal ingestion', type: :request do
  let(:account) { create(:account) }
  let(:portal) { create(:portal, account: account) }
  let(:assistant) { create(:captain_assistant, account: account) }
  let(:url) { "https://help.example.test/hc/#{portal.slug}/articles/policy" }
  let(:document) do
    create(:captain_document, assistant: assistant, external_link: url, content: 'Indexed before password', status: :available)
  end

  around do |example|
    with_modified_env(FRONTEND_URL: 'https://app.example.test', HELPCENTER_URL: 'https://help.example.test') { example.run }
  end

  before do
    document
    portal.update!(config: portal.config.merge('visibility' => 'private_with_password'), password: 'TestProtectedPortal123!')
  end

  it 'rejects direct ingestion before estimation or persistence' do
    admin = create(:user, account: account, role: :administrator)
    expect(Captain::Documents::UsageEstimate).not_to receive(:for_upload)
    expect do
      post "/api/v1/accounts/#{account.id}/captain/documents",
           params: { document: { assistant_id: assistant.id, external_link: "#{url}-new" } }, headers: admin.create_new_auth_token, as: :json
    end.not_to change(Captain::Document, :count)
    expect(response).to have_http_status(:unprocessable_entity)
    expect(response.parsed_body['error']).to eq(I18n.t('captain_sources.password_protected'))
  end

  it 'blocks fallback crawling before any HTTP request' do
    expect(SafeFetch).not_to receive(:fetch)
    crawler = Captain::Tools::SimplePageCrawlService.new(url)
    expect(crawler.status_code).to eq(403)
    expect(crawler).not_to be_success
    expect(crawler.body_markdown).to be_blank
  end

  it 'blocks Firecrawl refresh before calling its API' do
    allow(Captain::Tools::FirecrawlService).to receive(:configured?).and_return(true)
    expect(Captain::Tools::FirecrawlService).not_to receive(:new)
    result = Captain::Documents::SinglePageFetcher.new(url).fetch
    expect(result).to have_attributes(success: false, error_code: 'access_denied')
  end

  it 'rejects a root crawl queued before the portal was protected' do
    expect(Captain::Tools::FirecrawlService).not_to receive(:new)
    expect(Captain::Tools::SimplePageCrawlService).not_to receive(:new)
    Captain::Documents::CrawlJob.perform_now(document)
    expect(document.reload).to have_attributes(sync_status: 'failed', last_sync_error_code: 'access_denied', content: 'Indexed before password')
  end

  it 'permanently rejects a fallback page queued before protection without replacing its indexed content' do
    expect do
      Captain::Tools::SimplePageCrawlParserJob.new.perform(assistant_id: assistant.id, page_link: url)
    end.to raise_error(Captain::Tools::SimplePageCrawlParserJob::PermanentCrawlError)
    expect(document.reload).to have_attributes(last_sync_error_code: 'access_denied', content: 'Indexed before password')
  end

  it 'ignores Firecrawl snapshots arriving after protection was enabled' do
    payload = { markdown: 'PRIVATE_CALLBACK_CONTENT', metadata: { 'sourceURL' => url, 'url' => 'https://public.example', 'title' => 'Private' } }
    expect do
      Captain::Tools::FirecrawlParserJob.perform_now(assistant_id: assistant.id, payload: payload)
    end.not_to change(Captain::Document, :count)
    expect(document.reload.content).to eq('Indexed before password')

    payload[:metadata]['sourceURL'] = "#{url}-new"
    expect do
      Captain::Tools::FirecrawlParserJob.perform_now(assistant_id: assistant.id, payload: payload)
    end.not_to change(Captain::Document, :count)
  end

  it 'does not generate new FAQs or spend AI units from an older cached document' do
    expect(Captain::Llm::FaqGeneratorService).not_to receive(:new)
    expect do
      Captain::Documents::ResponseBuilderJob.perform_now(document)
    end.not_to change(AiUsageEvent, :count)
    expect(document.responses).to be_empty
    expect(document.reload.last_sync_error_code).to eq('access_denied')
  end
end
