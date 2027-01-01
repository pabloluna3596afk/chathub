require 'rails_helper'

# rubocop:disable RSpec/DescribeMethod, RSpec/SpecFilePathFormat
# a tool can never be pointed at the company's internal network, neither when it is saved nor when it is called.
RSpec.describe Captain::CustomTool, 'with internal addresses' do
  let(:account) { create(:account) }
  let(:assistant) { create(:captain_assistant, account: account) }

  [
    'http://127.0.0.1/admin', 'https://127.0.0.1/admin', 'https://localhost/admin', 'https://10.0.0.5/internal',
    'https://192.168.1.10/router', 'https://169.254.169.254/latest/meta-data/', 'https://[::1]/admin', 'ftp://example.com/file',
    'file:///etc/passwd'
  ].each do |url|
    it "refuses to save a tool that points at #{url}" do
      tool = build(:captain_custom_tool, account: account, assistant: assistant, endpoint_url: url)
      expect(tool).not_to be_valid
    end
  end

  it 'refuses at call time a good-looking host that resolves to a private address' do
    custom_tool = create(:captain_custom_tool, account: account, assistant: assistant, http_method: 'GET', response_template: nil,
                                               endpoint_url: 'https://rebinding.example.com/data')
    allow(Resolv).to receive(:getaddresses).and_return(['10.0.0.9'])
    allow(Addrinfo).to receive(:getaddrinfo).and_return([Addrinfo.ip('10.0.0.9')])
    stub_request(:any, /.*/).to_return(status: 200, body: 'SECRET INTERNAL DATA')

    result = Captain::Tools::HttpTool.new(assistant, custom_tool).perform(Struct.new(:state).new({}))

    expect(result).to eq('An error occurred while executing the request')
    expect(a_request(:any, /.*/)).not_to have_been_made
  end
end
# rubocop:enable RSpec/DescribeMethod, RSpec/SpecFilePathFormat
