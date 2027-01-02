require 'rails_helper'

RSpec.describe Captain::Knowledge::PortalVisibility do
  let(:account) { create(:account) }
  let(:portal) { create(:portal, account: account) }
  let(:assistant) { create(:captain_assistant, account: account) }
  let(:url) { "https://help.example.test/hc/#{portal.slug}/articles/internal-policy" }
  let(:document) { create(:captain_document, assistant: assistant, external_link: url) }
  let(:faq) do
    create(:captain_assistant_response, assistant: assistant, documentable: document, question: 'Policy?', answer: 'PRIVATE_POLICY_CONTENT')
  end

  around do |example|
    with_modified_env(FRONTEND_URL: 'https://app.example.test', HELPCENTER_URL: 'https://help.example.test') { example.run }
  end

  it 'resolves shared hosts, locales and article paths using current portal visibility' do
    expect(described_class.protected_url?(url)).to be(false)
    portal.update!(config: portal.config.merge('visibility' => 'private_with_password'), password: 'TestProtectedPortal123!')
    [url, "https://help.example.test/hc/#{portal.slug}", "https://help.example.test/hc/#{portal.slug}/es/articles/policy",
     "https://APP.EXAMPLE.TEST/hc/#{portal.slug}", "https://help.example.test/hc/%#{portal.slug[0].ord.to_s(16)}#{portal.slug[1..]}"]
      .each { |source| expect(described_class.protected_url?(source)).to be(true) }
    expect(described_class.protected_url?("https://unrelated.example/hc/#{portal.slug}")).to be(false)
    expect(described_class.protected_url?("https://help.example.test/hc/#{portal.slug}-other")).to be(false)
  end

  it 'uses the real custom host even when its path names a different public portal' do
    other = create(:portal)
    portal.update!(custom_domain: 'private.example.test', config: portal.config.merge('visibility' => 'private_with_password'),
                   password: 'TestProtectedPortal123!')
    expect(described_class.protected_url?("https://PRIVATE.EXAMPLE.TEST/hc/#{other.slug}/articles/policy")).to be(true)
    expect(described_class.protected_url?('https://private.example.test/')).to be(true)
    expect(described_class.protected_url?("https://help.example.test/hc/#{other.slug}")).to be(false)
  end

  it 'does not reinterpret uploaded documents or unrelated web origins as protected portals' do
    expect(described_class.protected_url?('PDF:123')).to be(false)
    expect(described_class.protected_url?('MARKDOWN:123')).to be(false)
    expect(described_class.protected_url?('https://example.com/documentation')).to be(false)
    expect(described_class.protected_url?('https://[')).to be(false)
  end

  it 'removes previously indexed content from all external FAQ retrieval paths after protection is enabled' do
    faq
    translator = instance_double(Captain::Llm::TranslateQueryService, translate: 'Policy?')
    allow(Captain::Llm::TranslateQueryService).to receive(:new).and_return(translator)
    allow(Captain::AssistantResponse).to receive(:search).and_return(Captain::AssistantResponse.where(id: faq.id))
    allow(Captain::AssistantResponse).to receive(:nearest).and_return(Captain::AssistantResponse.where(id: faq.id))
    allow(Captain::Llm::EmbeddingService).to receive(:new).and_return(instance_double(Captain::Llm::EmbeddingService, get_embeddings: [[0.1]]))
    search = Captain::Tools::SearchDocumentationService.new(assistant)
    expect(search.execute(query: 'Policy?')).to include('PRIVATE_POLICY_CONTENT')

    portal.update!(config: portal.config.merge('visibility' => 'private_with_password'), password: 'TestProtectedPortal123!')
    context = Struct.new(:state).new({})
    results = [
      search.execute(query: 'Policy?'),
      Captain::Tools::SearchReplyDocumentationService.new(account: account, assistant: assistant).execute(query: 'Policy?'),
      Captain::Tools::FaqLookupTool.new(assistant).perform(context, query: 'Policy?')
    ]
    results.each { |result| expect(result).not_to include('PRIVATE_POLICY_CONTENT', url) }
    expect(context.state.dig(:cw_metadata, :faq_ids)).to be_nil
    expect(document.customer_visible_source_url).to be_nil
  end

  it 'preserves manual approved FAQs while excluding protected document answers' do
    faq
    user = create(:user, account: account, role: :administrator)
    manual = create(:captain_assistant_response, assistant: assistant, documentable: user)
    portal.update!(config: portal.config.merge('visibility' => 'private_with_password'), password: 'TestProtectedPortal123!')
    expect(described_class.filter_responses([faq, manual])).to eq([manual])
  end

  it 'preserves authorized internal Copilot article access to a protected portal' do
    user = create(:user, account: account, role: :administrator)
    article = create(:article, account: account, portal: portal, content: 'PRIVATE_POLICY_CONTENT')
    portal.update!(config: portal.config.merge('visibility' => 'private_with_password'), password: 'TestProtectedPortal123!')
    get_tool = Captain::Tools::Copilot::GetArticleService.new(assistant, user: user)
    search_tool = Captain::Tools::Copilot::SearchArticlesService.new(assistant, user: user)
    expect(get_tool).to be_active
    expect(search_tool).to be_active
    expect(get_tool.execute(article_id: article.id)).to include('PRIVATE_POLICY_CONTENT')
    expect(search_tool.execute(query: 'PRIVATE_POLICY_CONTENT')).to include('PRIVATE_POLICY_CONTENT')
    expect(Captain::Tools::Copilot::GetArticleService.new(assistant)).not_to be_active
  end
end
