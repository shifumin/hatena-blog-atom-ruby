# frozen_string_literal: true

require "spec_helper"
require_relative "../hatena_blog_updater"

RSpec.describe HatenaBlogUpdater do
  subject(:updater) { described_class.new }

  let(:api_key) { "test_api_key_12345" }
  let(:api_endpoint) { "https://blog.hatena.ne.jp/test-user/test-blog.hatenablog.com/atom/entry" }

  it_behaves_like "API key validation"

  describe "#update_entry" do
    let(:entry_id) { "13574176438046791234" }
    let(:entry_api_url) { "#{api_endpoint}/#{entry_id}" }
    let(:sample_response) do
      <<~XML
        <?xml version="1.0" encoding="utf-8"?>
        <entry xmlns="http://www.w3.org/2005/Atom"
               xmlns:app="http://www.w3.org/2007/app">
          <id>tag:blog.hatena.ne.jp,2013:blog-test-user-17680117126972923446-#{entry_id}</id>
          <link rel="edit" href="https://blog.hatena.ne.jp/test-user/test-blog.hatenablog.com/atom/entry/#{entry_id}"/>
          <link rel="alternate" type="text/html" href="https://test-blog.hatenablog.com/entry/2024/01/01/123456"/>
          <author><name>test-user</name></author>
          <title>Updated Article Title</title>
          <published>2024-01-01T12:34:56+09:00</published>
          <updated>2024-01-02T10:00:00+09:00</updated>
          <content type="text/x-markdown"># Updated Content</content>
          <app:control>
            <app:draft>no</app:draft>
          </app:control>
        </entry>
      XML
    end

    # Helper method for common update call
    def perform_update(url_or_id: entry_id, title: "Test", content: "Content", draft: false, categories: [],
                       updated: nil, preserve: false, scheduled: false)
      updater.update_entry(
        entry_url_or_id: url_or_id,
        title: title,
        content: content,
        draft: draft,
        categories: categories,
        updated: updated,
        preserve: preserve,
        scheduled: scheduled
      )
    end

    context "when updating with entry ID" do
      before do
        stub_request(:put, entry_api_url)
          .with(headers: { "Accept" => "application/atom+xml", "Content-Type" => "application/atom+xml",
                           "X-WSSE" => /UsernameToken/ })
          .to_return(status: 200, body: sample_response, headers: { "Content-Type" => "application/atom+xml" })
      end

      it "updates entry successfully" do
        result = perform_update(title: "Updated Title", content: "# Updated Content")
        expect(result[:title]).to eq("Updated Article Title")
      end

      it "sends correct XML with draft: no" do
        perform_update

        expect(WebMock).to(have_requested(:put, entry_api_url)
          .with { |req| req.body.include?("<app:draft>no</app:draft>") })
      end
    end

    context "when updating with draft: true" do
      before do
        stub_request(:put, entry_api_url)
          .with(headers: { "X-WSSE" => /UsernameToken/ })
          .to_return(status: 200, body: sample_response, headers: { "Content-Type" => "application/atom+xml" })
      end

      it "sends app:draft as yes" do
        perform_update(draft: true)

        expect(WebMock).to(have_requested(:put, entry_api_url)
          .with { |req| req.body.include?("<app:draft>yes</app:draft>") })
      end
    end

    context "when updating with scheduled: true" do
      before do
        stub_request(:put, entry_api_url)
          .with(headers: { "X-WSSE" => /UsernameToken/ })
          .to_return(status: 200, body: sample_response, headers: { "Content-Type" => "application/atom+xml" })
      end

      it "keeps app:draft yes and adds hatenablog:scheduled with the schedule time" do
        perform_update(draft: true, updated: "2030-01-01T20:00:00+09:00", scheduled: true)

        expect(WebMock).to(have_requested(:put, entry_api_url).with do |req|
          req.body.include?("xmlns:hatenablog='http://www.hatena.ne.jp/info/xmlns#hatenablog'") &&
            req.body.include?("<app:draft>yes</app:draft>") &&
            req.body.include?("<hatenablog:scheduled>yes</hatenablog:scheduled>") &&
            req.body.include?("<updated>2030-01-01T20:00:00+09:00</updated>")
        end)
      end

      it "omits hatenablog:scheduled by default" do
        perform_update(draft: true)

        expect(WebMock).to(have_requested(:put, entry_api_url)
          .with { |req| !req.body.include?("scheduled") })
      end

      it "raises ArgumentError without sending when draft is false" do
        expect { perform_update(draft: false, updated: "2030-01-01T20:00:00+09:00", scheduled: true) }
          .to raise_error(ArgumentError, /draft/)
        expect(WebMock).not_to have_requested(:put, entry_api_url)
      end

      it "raises ArgumentError without sending when updated is not given" do
        expect { perform_update(draft: true, scheduled: true) }.to raise_error(ArgumentError, /updated/)
        expect(WebMock).not_to have_requested(:put, entry_api_url)
      end
    end

    context "when updating with categories" do
      before do
        stub_request(:put, entry_api_url)
          .with(headers: { "X-WSSE" => /UsernameToken/ })
          .to_return(status: 200, body: sample_response, headers: { "Content-Type" => "application/atom+xml" })
      end

      it "includes category elements in XML" do
        perform_update(categories: %w[Ruby API])

        expect(WebMock).to(have_requested(:put, entry_api_url)
          .with { |req| req.body.include?("<category term='Ruby'/>") && req.body.include?("<category term='API'/>") })
      end

      it "handles empty categories array" do
        perform_update(categories: [])

        expect(WebMock).to(have_requested(:put, entry_api_url)
          .with { |req| !req.body.include?("<category") })
      end

      it "handles single category" do
        perform_update(categories: ["Programming"])

        expect(WebMock).to(have_requested(:put, entry_api_url)
          .with { |req| req.body.include?("<category term='Programming'/>") })
      end
    end

    context "when updating with custom updated datetime" do
      before do
        stub_request(:put, entry_api_url)
          .with(headers: { "X-WSSE" => /UsernameToken/ })
          .to_return(status: 200, body: sample_response, headers: { "Content-Type" => "application/atom+xml" })
      end

      it "uses provided updated datetime" do
        custom_time = "2024-12-31T12:00:00+09:00"
        perform_update(updated: custom_time)

        expect(WebMock).to(have_requested(:put, entry_api_url)
          .with { |req| req.body.include?("<updated>#{custom_time}</updated>") })
      end

      it "uses current time when updated is nil" do
        perform_update(updated: nil)

        expect(WebMock).to(have_requested(:put, entry_api_url)
          .with { |req| req.body.include?("<updated>") })
      end
    end

    context "when updating with entry URL (entry ID format)" do
      let(:entry_url) { "https://test-blog.hatenablog.com/entry/20240101/#{entry_id}" }
      let(:url_entry_api) { "#{api_endpoint}/20240101/#{entry_id}" }

      before do
        stub_request(:put, url_entry_api)
          .with(headers: { "X-WSSE" => /UsernameToken/ })
          .to_return(status: 200, body: sample_response, headers: { "Content-Type" => "application/atom+xml" })
      end

      it "extracts entry ID from URL and updates" do
        result = perform_update(url_or_id: entry_url, title: "Updated Title")
        expect(result[:title]).to eq("Updated Article Title")
      end
    end

    context "when updating with edit URL" do
      let(:edit_url) { "https://blog.hatena.ne.jp/test-user/test-blog.hatenablog.com/edit?entry=#{entry_id}" }

      before do
        stub_request(:put, entry_api_url)
          .with(headers: { "X-WSSE" => /UsernameToken/ })
          .to_return(status: 200, body: sample_response, headers: { "Content-Type" => "application/atom+xml" })
      end

      it "extracts entry ID from query parameter and updates" do
        result = perform_update(url_or_id: edit_url, title: "Updated Title")
        expect(result[:title]).to eq("Updated Article Title")
      end
    end

    context "when updating with edit URL missing entry parameter" do
      let(:edit_url_without_entry) { "https://blog.hatena.ne.jp/test-user/test-blog.hatenablog.com/edit" }

      it "raises ArgumentError" do
        expect { perform_update(url_or_id: edit_url_without_entry) }
          .to raise_error(ArgumentError, /編集URLにentryパラメータがありません/)
      end
    end

    context "when updating with date-based URL" do
      let(:date_based_url) { "https://test-blog.hatenablog.com/entry/2024/01/01/123456" }
      let(:entry_list_response) do
        <<~XML
          <?xml version="1.0" encoding="utf-8"?>
          <feed xmlns="http://www.w3.org/2005/Atom">
            <entry>
              <id>tag:blog.hatena.ne.jp,2013:blog-test-user-17680117126972923446-#{entry_id}</id>
              <link rel="alternate" type="text/html" href="https://test-blog.hatenablog.com/entry/2024/01/01/123456"/>
              <published>2024-01-01T12:34:56+09:00</published>
              <title>Test Entry</title>
            </entry>
          </feed>
        XML
      end

      before do
        stub_request(:get, api_endpoint)
          .with(headers: { "X-WSSE" => /UsernameToken/ })
          .to_return(status: 200, body: entry_list_response, headers: { "Content-Type" => "application/atom+xml" })

        stub_request(:put, entry_api_url)
          .with(headers: { "X-WSSE" => /UsernameToken/ })
          .to_return(status: 200, body: sample_response, headers: { "Content-Type" => "application/atom+xml" })
      end

      it "searches for entry and updates" do
        result = perform_update(url_or_id: date_based_url, title: "Updated Title")
        expect(result[:title]).to eq("Updated Article Title")
      end
    end

    context "when parsing response" do
      let(:result) { perform_update }

      before do
        stub_request(:put, entry_api_url)
          .with(headers: { "X-WSSE" => /UsernameToken/ })
          .to_return(status: 200, body: sample_response, headers: { "Content-Type" => "application/atom+xml" })
      end

      it "extracts title from response" do
        expect(result[:title]).to eq("Updated Article Title")
      end

      it "extracts url from alternate link" do
        expect(result[:url]).to eq("https://test-blog.hatenablog.com/entry/2024/01/01/123456")
      end

      it "builds edit_url from entry id" do
        expect(result[:edit_url]).to eq("https://blog.hatena.ne.jp/test-user/test-blog.hatenablog.com/edit?entry=#{entry_id}")
      end

      it "extracts published date" do
        expect(result[:published]).to eq("2024-01-01T12:34:56+09:00")
      end
    end

    context "when API returns error" do
      context "with 401 Unauthorized" do
        before do
          stub_request(:put, entry_api_url)
            .with(headers: { "X-WSSE" => /UsernameToken/ })
            .to_return(status: 401, body: "Unauthorized", headers: {})
        end

        it "raises an error with status code" do
          expect { perform_update }.to raise_error(/APIリクエストが失敗しました: 401/)
        end
      end

      context "with 404 Not Found" do
        before do
          stub_request(:put, entry_api_url)
            .with(headers: { "X-WSSE" => /UsernameToken/ })
            .to_return(status: 404, body: "Not Found", headers: {})
        end

        it "raises an error with status code" do
          expect { perform_update }.to raise_error(/APIリクエストが失敗しました: 404/)
        end
      end

      context "with 500 Internal Server Error" do
        before do
          stub_request(:put, entry_api_url)
            .with(headers: { "X-WSSE" => /UsernameToken/ })
            .to_return(status: 500, body: "Internal Server Error", headers: {})
        end

        it "raises an error with status code and body" do
          expect { perform_update }.to raise_error(/APIリクエストが失敗しました: 500.*Internal Server Error/m)
        end
      end
    end

    # 回帰テスト: published 日時が target と偶然一致する別記事が、
    # URL完全一致の記事（後続ページ）より優先されてはならない
    context "when another entry's published time coincides with target time (date-based URL)" do
      let(:date_based_url) { "https://test-blog.hatenablog.com/entry/2024/03/15/120000" }
      let(:list_response_first_page) do
        <<~XML
          <?xml version="1.0" encoding="utf-8"?>
          <feed xmlns="http://www.w3.org/2005/Atom">
            <link rel="next" href="https://blog.hatena.ne.jp/test-user/test-blog.hatenablog.com/atom/entry?page=2"/>
            <entry>
              <id>tag:blog.hatena.ne.jp,2013:blog-test-user-17680117126972923446-8888</id>
              <link rel="alternate" type="text/html" href="https://test-blog.hatenablog.com/entry/2024/03/14/120000"/>
              <published>2024-03-15T12:00:00+09:00</published>
              <title>Coincidental Time Article</title>
            </entry>
          </feed>
        XML
      end
      let(:list_response_second_page) do
        <<~XML
          <?xml version="1.0" encoding="utf-8"?>
          <feed xmlns="http://www.w3.org/2005/Atom">
            <entry>
              <id>tag:blog.hatena.ne.jp,2013:blog-test-user-17680117126972923446-9999</id>
              <link rel="alternate" type="text/html" href="https://test-blog.hatenablog.com/entry/2024/03/15/120000"/>
              <published>2024-04-01T08:00:00+09:00</published>
              <title>True Target Article</title>
            </entry>
          </feed>
        XML
      end
      let(:put_response) do
        <<~XML
          <?xml version="1.0" encoding="utf-8"?>
          <entry xmlns="http://www.w3.org/2005/Atom"
                 xmlns:app="http://www.w3.org/2007/app">
            <id>tag:blog.hatena.ne.jp,2013:blog-test-user-17680117126972923446-9999</id>
            <link rel="edit" href="https://blog.hatena.ne.jp/test-user/test-blog.hatenablog.com/atom/entry/9999"/>
            <link rel="alternate" type="text/html" href="https://test-blog.hatenablog.com/entry/2024/03/15/120000"/>
            <title>True Target Article</title>
            <published>2024-04-01T08:00:00+09:00</published>
            <content type="text/x-markdown">True target body</content>
            <app:control><app:draft>no</app:draft></app:control>
          </entry>
        XML
      end

      before do
        atom_xml_headers = { "Content-Type" => "application/atom+xml" }
        stub_request(:get, api_endpoint)
          .with(headers: { "X-WSSE" => /UsernameToken/ })
          .to_return(status: 200, body: list_response_first_page, headers: atom_xml_headers)

        stub_request(:get, "#{api_endpoint}?page=2")
          .with(headers: { "X-WSSE" => /UsernameToken/ })
          .to_return(status: 200, body: list_response_second_page, headers: atom_xml_headers)

        stub_request(:put, "#{api_endpoint}/9999")
          .with(headers: { "X-WSSE" => /UsernameToken/ })
          .to_return(status: 200, body: put_response, headers: atom_xml_headers)
      end

      it "updates the URL-exact match entry, not the coincidental published-time entry" do
        result = perform_update(url_or_id: date_based_url, title: "Updated Title")
        expect(result[:title]).to eq("True Target Article")
        expect(WebMock).to have_requested(:put, "#{api_endpoint}/9999")
      end
    end

    context "when date-based URL entry is not found" do
      let(:date_based_url) { "https://test-blog.hatenablog.com/entry/2024/01/01/999999" }
      let(:empty_response) { "<?xml version=\"1.0\"?>\n<feed xmlns=\"http://www.w3.org/2005/Atom\"></feed>" }

      before do
        stub_request(:get, api_endpoint)
          .with(headers: { "X-WSSE" => /UsernameToken/ })
          .to_return(status: 200, body: empty_response, headers: { "Content-Type" => "application/atom+xml" })
      end

      it "raises an error" do
        expect { perform_update(url_or_id: date_based_url) }.to raise_error(/指定された日付の記事が見つかりませんでした/)
      end
    end

    context "when updating with preserve option" do
      let(:existing_entry_response) do
        <<~XML
          <?xml version="1.0" encoding="utf-8"?>
          <entry xmlns="http://www.w3.org/2005/Atom"
                 xmlns:app="http://www.w3.org/2007/app">
            <id>tag:blog.hatena.ne.jp,2013:blog-test-user-17680117126972923446-#{entry_id}</id>
            <title>Existing Title</title>
            <category term="ExistingTag1"/>
            <category term="ExistingTag2"/>
            <updated>2024-06-15T10:30:00+09:00</updated>
            <published>2024-01-01T12:34:56+09:00</published>
          </entry>
        XML
      end

      before do
        stub_request(:get, entry_api_url)
          .with(headers: { "X-WSSE" => /UsernameToken/ })
          .to_return(status: 200, body: existing_entry_response, headers: { "Content-Type" => "application/atom+xml" })

        stub_request(:put, entry_api_url)
          .with(headers: { "X-WSSE" => /UsernameToken/ })
          .to_return(status: 200, body: sample_response, headers: { "Content-Type" => "application/atom+xml" })
      end

      it "fetches existing entry and preserves categories when not specified" do
        perform_update(preserve: true, categories: [])

        expect(WebMock).to(have_requested(:get, entry_api_url))
        expect(WebMock).to(have_requested(:put, entry_api_url)
          .with do |req|
            req.body.include?("<category term='ExistingTag1'/>") &&
              req.body.include?("<category term='ExistingTag2'/>")
          end)
      end

      it "fetches existing entry and preserves updated datetime when not specified" do
        perform_update(preserve: true, updated: nil)

        expect(WebMock).to(have_requested(:get, entry_api_url))
        expect(WebMock).to(have_requested(:put, entry_api_url)
          .with { |req| req.body.include?("<updated>2024-06-15T10:30:00+09:00</updated>") })
      end

      it "uses provided categories instead of existing ones when specified" do
        perform_update(preserve: true, categories: %w[NewTag])

        expect(WebMock).to(have_requested(:put, entry_api_url)
          .with { |req| req.body.include?("<category term='NewTag'/>") && !req.body.include?("ExistingTag") })
      end

      it "uses provided updated datetime instead of existing one when specified" do
        custom_time = "2025-01-01T00:00:00+09:00"
        perform_update(preserve: true, updated: custom_time)

        expect(WebMock).to(have_requested(:put, entry_api_url)
          .with { |req| req.body.include?("<updated>#{custom_time}</updated>") })
      end

      it "does not fetch existing entry when preserve is false" do
        perform_update(preserve: false)

        expect(WebMock).not_to(have_requested(:get, entry_api_url))
      end

      it "keeps the existing updated datetime as the schedule time when scheduled without updated" do
        perform_update(preserve: true, draft: true, scheduled: true)

        expect(WebMock).to(have_requested(:put, entry_api_url).with do |req|
          req.body.include?("<hatenablog:scheduled>yes</hatenablog:scheduled>") &&
            req.body.include?("<updated>2024-06-15T10:30:00+09:00</updated>")
        end)
      end
    end
  end

  describe "#fetch_existing_entry" do
    let(:entry_id) { "13574176438046791234" }
    let(:entry_api_url) { "#{api_endpoint}/#{entry_id}" }
    let(:existing_entry_response) do
      <<~XML
        <?xml version="1.0" encoding="utf-8"?>
        <entry xmlns="http://www.w3.org/2005/Atom">
          <category term="Ruby"/>
          <category term="API"/>
          <updated>2024-06-15T10:30:00+09:00</updated>
        </entry>
      XML
    end

    before do
      stub_request(:get, entry_api_url)
        .with(headers: { "X-WSSE" => /UsernameToken/ })
        .to_return(status: 200, body: existing_entry_response, headers: { "Content-Type" => "application/atom+xml" })
    end

    it "returns categories from existing entry" do
      result = updater.fetch_existing_entry(entry_id)
      expect(result[:categories]).to eq(%w[Ruby API])
    end

    it "returns updated datetime from existing entry" do
      result = updater.fetch_existing_entry(entry_id)
      expect(result[:updated]).to eq("2024-06-15T10:30:00+09:00")
    end
  end
end
