require 'rails_helper'

RSpec.describe 'Campaigns API', type: :request do
  let(:account) { create(:account) }

  describe 'server-side campaign order' do
    let(:administrator) { create(:user, account: account, role: :administrator) }
    let(:inbox_a) { create(:channel_sms, account: account).inbox.tap { |inbox| inbox.update!(name: 'Zulu') } }
    let(:inbox_b) { create(:channel_sms, account: account).inbox.tap { |inbox| inbox.update!(name: 'Alpha') } }
    let!(:alpha) do
      create(:campaign, account: account, inbox: inbox_a, title: 'Alpha', campaign_status: :draft,
                        scheduled_at: 2.days.from_now, execution_stats: { audience_total: 100, delivered: 2, read: 1 })
    end
    let!(:zulu) do
      create(:campaign, account: account, inbox: inbox_b, title: 'Zulu', campaign_status: :completed,
                        scheduled_at: 1.day.from_now, execution_stats: { audience_total: 2, delivered: 5, read: 2 })
    end

    directions = ['', '-']
    { title: :alpha, campaign_status: :zulu, inbox: :zulu, scheduled_at: :zulu, audience: :zulu, delivered: :alpha }.each do |sort, first|
      directions.each do |direction|
        it "orders #{sort} #{direction == '-' ? 'descending' : 'ascending'} before returning the collection" do
          create(:campaign)
          get "/api/v1/accounts/#{account.id}/campaigns", params: { sort: "#{direction}#{sort}" },
                                                          headers: administrator.create_new_auth_token

          expect(response).to have_http_status(:success)
          expected = first == :alpha ? [alpha.display_id, zulu.display_id] : [zulu.display_id, alpha.display_id]
          expected.reverse! if direction == '-'
          expect(response.parsed_body.pluck('id')).to eq(expected)
        end
      end
    end

    ['title DESC', ['title'], { title: 'desc' }, 'unknown'].each do |sort|
      it "rejects unsupported sort #{sort.inspect}" do
        get "/api/v1/accounts/#{account.id}/campaigns", params: { sort: sort }, headers: administrator.create_new_auth_token

        expect(response).to have_http_status(:unprocessable_entity)
        expect(response.parsed_body['error']).to eq('invalid_sort')
      end
    end
  end

  describe 'POST /api/v1/accounts/{account.id}/campaigns/preview_audience' do
    let(:administrator) { create(:user, account: account, role: :administrator) }
    let(:inbox) { create(:channel_sms, account: account).inbox }
    let(:campaign) { create(:campaign, account: account, inbox: inbox, sender: administrator) }
    let(:label) { create(:label, account: account) }
    let(:contact) { create(:contact, account: account, name: 'Ana') }
    let(:url) { "/api/v1/accounts/#{account.id}/campaigns/preview_audience" }
    let(:attributes) do
      {
        inbox_id: inbox.id, campaign_id: campaign.display_id, audience: [{ type: 'Label', id: label.id }],
        template_params: { processed_params: { body: { name: '{{ contact.name }}' } } }
      }
    end

    before { contact.update_labels([label.title]) }

    it 'returns resolved values for an audience contact without persisting template changes' do
      original = campaign.template_params.deep_dup
      post url, params: attributes, headers: administrator.create_new_auth_token, as: :json

      expect(response).to have_http_status(:success)
      expect(response.parsed_body.dig('template_preview', 'processed_params', 'body', 'name')).to eq('Ana')
      expect(response.parsed_body.dig('template_preview', 'contact', 'id')).to eq(contact.id)
      expect(campaign.reload.template_params).to eq(original)
    end

    it 'does not expose audience values to agents' do
      agent = create(:user, account: account, role: :agent)
      post url, params: attributes, headers: agent.create_new_auth_token, as: :json

      expect(response).to have_http_status(:unauthorized)
    end

    it 'rejects a saved campaign from another inbox' do
      other_inbox = create(:channel_sms, account: account).inbox
      post url, params: attributes.merge(inbox_id: other_inbox.id), headers: administrator.create_new_auth_token, as: :json

      expect(response).to have_http_status(:not_found)
    end

    it 'rejects an undocumented preview mode at the request boundary' do
      post url, params: attributes.merge(preview_mode: ['sample']), headers: administrator.create_new_auth_token, as: :json

      expect(response).to have_http_status(:unprocessable_entity)
    end

    ['1', 0, -1, 1.5, true, [], { id: 1 }, 2**63].each do |invalid_cursor|
      it "rejects invalid count cursor #{invalid_cursor.inspect}" do
        post url, params: attributes.merge(preview_mode: 'count', cursor: invalid_cursor),
                  headers: administrator.create_new_auth_token, as: :json

        expect(response).to have_http_status(:unprocessable_entity)
        expect(response.parsed_body['error']).to eq('invalid_preview_cursor')
      end
    end

    it 'keeps the cursor inside the current account audience' do
      outsider = create(:contact)
      post url, params: attributes.merge(preview_mode: 'count', cursor: outsider.id),
                headers: administrator.create_new_auth_token, as: :json

      expect(response).to have_http_status(:success)
      expect(response.parsed_body.dig('delivery', 'processed')).to eq(0)
      expect(response.parsed_body.dig('delivery', 'next_cursor')).to be_nil
      expect(response.parsed_body.dig('delivery', 'omissions')).to be_empty
    end

    it 'does not count an inbox from another account' do
      foreign_inbox = create(:inbox)
      post url, params: attributes.merge(preview_mode: 'count', inbox_id: foreign_inbox.id),
                headers: administrator.create_new_auth_token, as: :json

      expect(response).to have_http_status(:not_found)
    end

    it 'keeps count cursors unavailable to agents' do
      agent = create(:user, account: account, role: :agent)
      post url, params: attributes.merge(preview_mode: 'count', cursor: contact.id), headers: agent.create_new_auth_token, as: :json

      expect(response).to have_http_status(:unauthorized)
    end
  end

  describe 'GET /api/v1/accounts/{account.id}/campaigns' do
    context 'when it is an unauthenticated user' do
      it 'returns unauthorized' do
        get "/api/v1/accounts/#{account.id}/campaigns"

        expect(response).to have_http_status(:unauthorized)
      end
    end

    context 'when it is an authenticated user' do
      let(:agent) { create(:user, account: account, role: :agent) }
      let(:administrator) { create(:user, account: account, role: :administrator) }
      let(:inbox) { create(:inbox, account: account) }
      let!(:campaign) { create(:campaign, account: account, inbox: inbox, trigger_rules: { url: 'https://test.com' }) }

      it 'returns unauthorized for agents' do
        get "/api/v1/accounts/#{account.id}/campaigns",
            headers: agent.create_new_auth_token,
            as: :json

        expect(response).to have_http_status(:unauthorized)
      end

      it 'returns all campaigns to administrators' do
        get "/api/v1/accounts/#{account.id}/campaigns",
            headers: administrator.create_new_auth_token,
            as: :json

        expect(response).to have_http_status(:success)
        body = JSON.parse(response.body, symbolize_names: true)
        expect(body.first[:id]).to eq(campaign.display_id)
      end
    end
  end

  describe 'GET /api/v1/accounts/{account.id}/campaigns/:id' do
    let(:campaign) { create(:campaign, account: account, trigger_rules: { url: 'https://test.com' }) }

    context 'when it is an unauthenticated user' do
      it 'returns unauthorized' do
        get "/api/v1/accounts/#{account.id}/campaigns/#{campaign.display_id}"

        expect(response).to have_http_status(:unauthorized)
      end
    end

    context 'when it is an authenticated user' do
      let(:agent) { create(:user, account: account, role: :agent) }
      let(:administrator) { create(:user, account: account, role: :administrator) }

      it 'returns unauthorized for agents' do
        get "/api/v1/accounts/#{account.id}/campaigns/#{campaign.display_id}",
            headers: agent.create_new_auth_token,
            as: :json

        expect(response).to have_http_status(:unauthorized)
      end

      it 'shows the campaign for administrators' do
        get "/api/v1/accounts/#{account.id}/campaigns/#{campaign.display_id}",
            headers: administrator.create_new_auth_token,
            as: :json

        expect(response).to have_http_status(:success)
        expect(JSON.parse(response.body, symbolize_names: true)[:id]).to eq(campaign.display_id)
      end
    end
  end

  describe 'POST /api/v1/accounts/{account.id}/campaigns' do
    let(:inbox) { create(:inbox, account: account) }

    context 'when it is an unauthenticated user' do
      it 'returns unauthorized' do
        post "/api/v1/accounts/#{account.id}/campaigns",
             params: { inbox_id: inbox.id, title: 'test', message: 'test message' },
             as: :json

        expect(response).to have_http_status(:unauthorized)
      end
    end

    context 'when it is an authenticated user' do
      let(:agent) { create(:user, account: account, role: :agent) }
      let(:administrator) { create(:user, account: account, role: :administrator) }

      it 'returns unauthorized for agents' do
        post "/api/v1/accounts/#{account.id}/campaigns",
             params: { inbox_id: inbox.id, title: 'test', message: 'test message' },
             headers: agent.create_new_auth_token,
             as: :json

        expect(response).to have_http_status(:unauthorized)
      end

      it 'creates a new campaign' do
        post "/api/v1/accounts/#{account.id}/campaigns",
             params: { inbox_id: inbox.id, title: 'test', message: 'test message' },
             headers: administrator.create_new_auth_token,
             as: :json

        expect(response).to have_http_status(:success)
        expect(JSON.parse(response.body, symbolize_names: true)[:title]).to eq('test')
      end

      it 'creates a new ongoing campaign' do
        post "/api/v1/accounts/#{account.id}/campaigns",
             params: { inbox_id: inbox.id, title: 'test', message: 'test message', trigger_rules: { url: 'https://test.com' } },
             headers: administrator.create_new_auth_token,
             as: :json

        expect(response).to have_http_status(:success)
        expect(JSON.parse(response.body, symbolize_names: true)[:title]).to eq('test')
      end

      it 'throws error when invalid url provided for ongoing campaign' do
        post "/api/v1/accounts/#{account.id}/campaigns",
             params: { inbox_id: inbox.id, title: 'test', message: 'test message', trigger_rules: { url: 'javascript' } },
             headers: administrator.create_new_auth_token,
             as: :json

        expect(response).to have_http_status(:unprocessable_entity)
      end

      it 'creates a new oneoff campaign' do
        twilio_sms = create(:channel_twilio_sms, account: account)
        twilio_inbox = create(:inbox, channel: twilio_sms, account: account)
        label1 = create(:label, account: account)
        label2 = create(:label, account: account)
        scheduled_at = 2.days.from_now

        post "/api/v1/accounts/#{account.id}/campaigns",
             params: {
               inbox_id: twilio_inbox.id, title: 'test', message: 'test message',
               scheduled_at: scheduled_at,
               audience: [{ type: 'Label', id: label1.id }, { type: 'Label', id: label2.id }]
             },
             headers: administrator.create_new_auth_token,
             as: :json

        expect(response).to have_http_status(:success)
        response_data = JSON.parse(response.body, symbolize_names: true)
        expect(response_data[:campaign_type]).to eq('one_off')
        expect(response_data[:scheduled_at].present?).to be true
        expect(response_data[:scheduled_at]).to eq(scheduled_at.to_i)
        expect(response_data[:audience].pluck(:id)).to include(label1.id, label2.id)
      end
    end
  end

  describe 'PATCH /api/v1/accounts/{account.id}/campaigns/:id' do
    let(:inbox) { create(:inbox, account: account) }
    let!(:campaign) { create(:campaign, account: account, trigger_rules: { url: 'https://test.com' }) }

    context 'when it is an unauthenticated user' do
      it 'returns unauthorized' do
        patch "/api/v1/accounts/#{account.id}/campaigns/#{campaign.display_id}",
              params: { inbox_id: inbox.id, title: 'test', message: 'test message' },
              as: :json

        expect(response).to have_http_status(:unauthorized)
      end
    end

    context 'when it is an authenticated user' do
      let(:agent) { create(:user, account: account, role: :agent) }
      let(:administrator) { create(:user, account: account, role: :administrator) }

      it 'returns unauthorized for agents' do
        patch "/api/v1/accounts/#{account.id}/campaigns/#{campaign.display_id}",
              params: { inbox_id: inbox.id, title: 'test', message: 'test message' },
              headers: agent.create_new_auth_token,
              as: :json

        expect(response).to have_http_status(:unauthorized)
      end

      it 'updates the campaign' do
        patch "/api/v1/accounts/#{account.id}/campaigns/#{campaign.display_id}",
              params: { inbox_id: inbox.id, title: 'test', message: 'test message' },
              headers: administrator.create_new_auth_token,
              as: :json

        expect(response).to have_http_status(:success)
        expect(JSON.parse(response.body, symbolize_names: true)[:title]).to eq('test')
      end
    end
  end

  describe 'DELETE /api/v1/accounts/{account.id}/campaigns/:id' do
    let(:inbox) { create(:inbox, account: account) }
    let!(:campaign) { create(:campaign, account: account, trigger_rules: { url: 'https://test.com' }) }

    context 'when it is an unauthenticated user' do
      it 'returns unauthorized' do
        delete "/api/v1/accounts/#{account.id}/campaigns/#{campaign.display_id}",
               as: :json

        expect(response).to have_http_status(:unauthorized)
      end
    end

    context 'when it is an authenticated user' do
      let(:agent) { create(:user, account: account, role: :agent) }
      let(:administrator) { create(:user, account: account, role: :administrator) }

      it 'return unauthorized if agent' do
        delete "/api/v1/accounts/#{account.id}/campaigns/#{campaign.display_id}",
               headers: agent.create_new_auth_token,
               as: :json

        expect(response).to have_http_status(:unauthorized)
      end

      it 'delete campaign if admin' do
        delete "/api/v1/accounts/#{account.id}/campaigns/#{campaign.display_id}",
               headers: administrator.create_new_auth_token,
               as: :json

        expect(response).to have_http_status(:success)
        expect(Campaign.exists?(campaign.display_id)).to be false
      end
    end
  end

  describe 'GET /api/v1/accounts/{account.id}/campaigns/{id}/export_recipients' do
    let(:administrator) { create(:user, account: account, role: :administrator) }
    let(:inbox) { create(:inbox, account: account) }
    let(:campaign) { create(:campaign, account: account, inbox: inbox, trigger_rules: { url: 'https://test.com' }) }
    let(:contact) { create(:contact, account: account, name: '=HYPERLINK(http://evil.example)', phone_number: '+593999999999') }

    before do
      account.enable_features!('customer_data_export')
      create(:campaign_recipient, account: account, campaign: campaign, inbox: inbox, contact: contact,
                                  phone_number: '+593999999999', error_message: '=1+1')
    end

    it 'escapes formula characters in the CSV' do
      get "/api/v1/accounts/#{account.id}/campaigns/#{campaign.display_id}/export_recipients",
          headers: administrator.create_new_auth_token

      expect(response).to have_http_status(:success)
      csv_content = response.body.force_encoding('UTF-8').delete_prefix("\xEF\xBB\xBF")
      row = CSV.parse(csv_content, headers: true).first
      expect(row['contact_name']).to eq("'=HYPERLINK(http://evil.example)")
      expect(row['phone_number']).to eq("'+593999999999")
      expect(row['error_message']).to eq("'=1+1")
    end

    it 'never stores a value as a formula in the XLSX' do
      get "/api/v1/accounts/#{account.id}/campaigns/#{campaign.display_id}/export_recipients",
          params: { export_format: 'xlsx' },
          headers: administrator.create_new_auth_token

      expect(response).to have_http_status(:success)
      xml = xlsx_xml(response.body)
      expect(xml[:sheets]).not_to include('<f>')
      expect(xml[:all]).to include('HYPERLINK')
    end
  end
end
