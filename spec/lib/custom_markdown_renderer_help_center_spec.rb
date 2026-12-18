require 'rails_helper'

RSpec.describe CustomMarkdownRenderer do
  it 'renders lists and nested formatting inside table cells' do
    markdown = "| Header |\n| --- |\n| <ul><li>One</li><li>**Two** <ol><li>Three</li></ol></li></ul> |\n"
    html = described_class.new.render(CommonMarker.render_doc(markdown, :DEFAULT, [:table]))

    expect(html).to include('<td><ul><li>One</li><li><strong>Two</strong> <ol><li>Three</li></ol></li></ul></td>')
  end

  it 'does not allow list attributes or other tags in table cells' do
    markdown = "| Header |\n| --- |\n| <script>alert(1)</script><ul onclick=\"x()\"><li class=\"y\">Text</li></ul> |\n"
    html = described_class.new.render(CommonMarker.render_doc(markdown, :DEFAULT, [:table]))

    expect(html).not_to include('<script', 'onclick', 'class="y"')
  end

  it 'does not render raw lists outside table cells' do
    html = described_class.new.render(CommonMarker.render_doc('Text <ul><li>One</li></ul>', :DEFAULT, [:table]))

    expect(html).not_to include('<ul>', '<li>')
  end

  it 'follows ordinary links by default' do
    html = described_class.new.render(CommonMarker.render_doc('[Link](https://example.com/page)', :DEFAULT))

    expect(html).to include('<a href="https://example.com/page">Link</a>')
  end

  it 'adds ugc only to links outside the allowed hosts' do
    markdown = '[a](/hc/help/articles/1) [b](https://help.example.com/x) [c](https://other.test/z "Other")'
    html = described_class.new(followed_hosts: ['help.example.com']).render(CommonMarker.render_doc(markdown, :DEFAULT))

    expect(html).to include('<a href="/hc/help/articles/1">a</a>')
    expect(html).to include('<a href="https://help.example.com/x">b</a>')
    expect(html).to include('<a href="https://other.test/z" rel="nofollow ugc" title="Other">c</a>')
  end

  it 'keeps dangerous links sanitized when host rules are provided' do
    html = described_class.new(followed_hosts: ['help.example.com']).render(CommonMarker.render_doc('[Link](javascript:alert(1))', :DEFAULT))

    expect(html).to include('<a href="">Link</a>')
  end

  it 'compares whole hostnames without case sensitivity or userinfo confusion' do
    markdown = '[a](https://HELP.EXAMPLE.COM/page) [b](https://help.example.com.evil.test) [c](https://help.example.com@evil.test)'
    html = described_class.new(followed_hosts: ['Help.Example.Com']).render(CommonMarker.render_doc(markdown, :DEFAULT))
    links = Nokogiri::HTML.fragment(html).css('a')

    expect(links[0]['rel']).to be_nil
    expect(links[1]['rel']).to eq('nofollow ugc')
    expect(links[2]['rel']).to eq('nofollow ugc')
  end

  it 'substitutes captured values literally in embeds' do
    markdown = '[link](https://gist.github.com/user\0name/abc123)'
    html = described_class.new.render(CommonMarker.render_doc(markdown, :DEFAULT))

    expect(html).to include('<script src="https://gist.github.com/user\0name/abc123.js"></script>')
    expect(html).not_to include('%{')
  end

  it 'does not expand placeholders inside captured embed values' do
    placeholder = ['%{', 'gist_id', '}'].join
    markdown = "[link](https://gist.github.com/#{placeholder}/abc123)"
    html = described_class.new.render(CommonMarker.render_doc(markdown, :DEFAULT))

    expect(html).to include("<script src=\"https://gist.github.com/#{placeholder}/abc123.js\"></script>")
  end
end
