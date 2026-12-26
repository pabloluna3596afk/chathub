require 'rails_helper'

RSpec.describe Captain::Assistant::ResponseParts do
  describe '#leaked_tool_call?' do
    ['{"query":"order"}', 'to=functions.create_order {"id":1}', 'Let me check to=functions.lookup'].each do |text|
      it "rejects leaked call #{text}" do
        parts = described_class.new([{ text: 'One moment' }, { text: text }])

        expect(parts.leaked_tool_call?).to be true
      end
    end

    ['Your order is ready', '[1,2]', '{not JSON}', 'The value is {amount}.', ''].each do |text|
      it "allows ordinary text #{text.inspect}" do
        expect(described_class.from_response(text).leaked_tool_call?).to be false
      end
    end
  end
end
