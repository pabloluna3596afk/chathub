require 'rails_helper'

# rubocop:disable RSpec/DescribeMethod, RSpec/SpecFilePathFormat
# an edited or deleted document stops feeding answers; one assistant never reads another one's knowledge.
RSpec.describe Captain::Tools::FaqLookupTool, 'after the knowledge changes' do
  let(:account) { create(:account) }
  let(:assistant) { create(:captain_assistant, account: account) }
  let(:other_assistant) { create(:captain_assistant, account: account) }
  let(:document) { create(:captain_document, account: account, assistant: assistant) }
  let(:tool_context) { Struct.new(:state).new({}) }
  let!(:old_answer) do
    create(:captain_assistant_response, assistant: assistant, documentable: document, question: 'Horario?', answer: 'Abrimos de 9 a 5',
                                        embedding: Array.new(1536, 0.1))
  end

  before do
    allow(Resolv).to receive(:getaddresses).and_return(['93.184.216.34'])
    create(:installation_config, name: 'CAPTAIN_OPEN_AI_API_KEY', value: 'test-key')
    embedding_service = instance_double(Captain::Llm::EmbeddingService, get_embedding: Array.new(1536, 0.1), get_embeddings: [Array.new(1536, 0.1)])
    allow(Captain::Llm::EmbeddingService).to receive(:new).and_return(embedding_service)
  end

  def lookup = described_class.new(assistant).perform(tool_context, query: 'horario')

  it 'answers from the document while it exists' do
    expect(lookup).to include('Abrimos de 9 a 5')
  end

  it 'stops using the old answer when the document is deleted' do
    document.destroy!

    expect(lookup).not_to include('Abrimos de 9 a 5')
  end

  it 'uses the new text once an answer is edited' do
    old_answer.update!(answer: 'Ahora abrimos de 8 a 6')

    expect(lookup).to include('Ahora abrimos de 8 a 6')
    expect(lookup).not_to include('Abrimos de 9 a 5')
  end

  it 'never reads the knowledge of another assistant' do
    create(:captain_assistant_response, assistant: other_assistant, question: 'Secreto?', answer: 'Descuento oculto del otro asistente',
                                        embedding: Array.new(1536, 0.1))

    expect(lookup).not_to include('Descuento oculto')
  end
end
# rubocop:enable RSpec/DescribeMethod, RSpec/SpecFilePathFormat
