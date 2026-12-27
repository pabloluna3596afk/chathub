require 'rails_helper'

RSpec.describe Captain::UsageBreakdownBuilder do
  let(:account) { create(:account) }
  let(:period) do
    AccountPlanUsage.create!(account: account, period_start: 10.days.ago, period_end: 10.days.from_now)
  end

  it 'keeps support-task units inside the account and billing period across a month boundary' do
    travel_to(Time.utc(2026, 2, 1, 12))
    period.update!(period_start: Time.utc(2026, 1, 31, 5), period_end: Time.utc(2026, 2, 2, 5))
    group_id = SecureRandom.uuid
    [
      [group_id, period.period_start - 1.second, 'ok', 9],
      [group_id, period.period_start, 'ok', 3],
      [group_id, Time.utc(2026, 2, 1), 'ok', 5],
      [SecureRandom.uuid, Time.utc(2026, 2, 1, 4, 59, 59), 'ok', 2],
      [SecureRandom.uuid, Time.utc(2026, 2, 1, 5), 'error', 7],
      [SecureRandom.uuid, period.period_end, 'ok', 9]
    ].each do |usage_group_id, created_at, status, units|
      AiUsageEvent.create!(account: account, bucket: 'internal', feature: 'summary', model: 'm', provider: 'p',
                           usage_group_id: usage_group_id, created_at: created_at, status: status, units: units)
    end
    AiUsageEvent.create!(account: create(:account), bucket: 'internal', feature: 'summary', model: 'm', provider: 'p',
                         usage_group_id: group_id, created_at: Time.current, units: 100)

    result = described_class.new(account: account, period: period, bucket: 'internal', include_idle: true).build

    expect(result[:buckets]['internal']).to contain_exactly(include(feature: :conversation_summary, operations: 2, units: 7))
  end

  it 'groups feature variants, counts distinct operations, and uses the maximum units per group' do
    rewrite_group_id = SecureRandom.uuid
    faq_group_id = SecureRandom.uuid
    latest_rewrite_event_at = 1.day.ago
    latest_faq_event_at = 1.hour.ago
    [
      ['professional', rewrite_group_id, 2.days.ago, 2], ['professional', rewrite_group_id, latest_rewrite_event_at, 4],
      ['friendly', SecureRandom.uuid, 3.days.ago, 1], ['faq_generation', faq_group_id, latest_faq_event_at, 1]
    ].each do |feature, group_id, created_at, units|
      AiUsageEvent.create!(account: account, bucket: Llm::UsageFeatureBuckets::FEATURE_BUCKETS.fetch(feature).to_s,
                           feature: feature, model: 'private-model', provider: 'private-provider',
                           usage_group_id: group_id, created_at: created_at, status: 'ok', cost_usd: 12, units: units,
                           input_tokens: 100)
    end
    AiUsageEvent.create!(account: account, bucket: 'internal', feature: 'summary', model: 'm', provider: 'p',
                         usage_group_id: SecureRandom.uuid, created_at: 1.hour.ago, status: 'error')

    result = described_class.new(account: account, period: period).build

    expect(result[:buckets]['internal']).to contain_exactly(
      include(feature: :rewrite_message, name: 'Rewrite messages', operations: 2, units: 5,
              last_used_at: be_within(1.second).of(latest_rewrite_event_at)),
      include(feature: :document_faq_generation, operations: 1, units: 1,
              last_used_at: be_within(1.second).of(latest_faq_event_at))
    )
    expect(result[:buckets]['captain_responses']).to be_blank
  end

  it 'assigns every configured feature to exactly one friendly group' do
    expect(described_class::FEATURE_GROUPS.keys).to match_array(Llm::UsageFeatureBuckets::FEATURE_BUCKETS.keys)
  end

  describe 'support tasks sentinel' do
    let(:groups) { described_class::FEATURE_GROUPS.values.uniq }

    it 'gives every usage group a role on the support tasks screen' do
      missing = groups - described_class::SUPPORT_TASKS.keys
      expect(missing).to be_empty, "Usage group(s) without a support task role: #{missing.join(', ')}"
    end

    it 'names every usage group in Spanish and English' do
      %i[en es].each do |locale|
        groups.each do |group|
          expect { I18n.t("captain.usage_breakdown.features.#{group}", locale: locale, raise: true) }
            .not_to raise_error, "#{group} has no #{locale} name"
        end
      end
    end

    it 'gives every listed task a simple title and a sentence in Spanish and English' do
      listed = groups.select { |group| described_class::LISTED_MODES.include?(described_class::SUPPORT_TASKS[group][:mode]) }
      keys = listed.product(%w[title description], %i[en es])
      keys.each do |group, part, locale|
        expect { I18n.t("captain.usage_breakdown.tasks.#{group}.#{part}", locale: locale, raise: true) }
          .not_to raise_error, "#{group} has no #{locale} #{part}"
      end
    end

    it 'gives every merged row a title and a sentence in Spanish and English' do
      rows = described_class::SUPPORT_TASKS.values.filter_map { |task| task[:row] }.uniq
      rows.product(%w[title description], %i[en es]).each do |row, part, locale|
        expect { I18n.t("captain.usage_breakdown.tasks.#{row}.#{part}", locale: locale, raise: true) }
          .not_to raise_error, "row #{row} has no #{locale} #{part}"
      end
    end

    it 'places every function of config/llm.yml in a usage group' do
      functions = YAML.load_file(Rails.root.join('config/llm.yml')).fetch('features').keys
      missing = functions - described_class::LLM_FEATURE_GROUPS.keys
      expect(missing).to be_empty, "config/llm.yml function(s) without a group: #{missing.join(', ')}"
      expect(groups).to include(*described_class::LLM_FEATURE_GROUPS.values)
    end

    it 'places every priced action of config/ai_units.yml in a usage group' do
      known = { 'short_call' => nil, 'pdf' => nil, 'text' => nil, 'audio' => :audio_transcription,
                'conversation_faq' => :conversation_faq, 'conversation_faq_match' => :conversation_faq,
                'embedding' => :embeddings, 'max_faqs_per_document' => nil }
      keys = YAML.load_file(Rails.root.join('config/ai_units.yml')).keys
      expect(keys - known.keys).to be_empty, "config/ai_units.yml action(s) without a group: #{(keys - known.keys).join(', ')}"
      expect(groups).to include(*known.values.compact)
    end
  end

  describe 'include_idle' do
    it 'lists the tasks that apply to the account even before they run, and never the free ones' do
      stub_request(:get, 'https://api.openai.com/v1/models').to_return(status: 200, body: '{}')
      account.enable_features!('captain_tasks', 'captain_integration')
      create(:integrations_hook, :openai, account: account, settings: { api_key: 'k', label_suggestion: true })
      result = described_class.new(account: account, period: nil, bucket: 'internal', include_idle: true).build
      rows = result[:buckets]['internal']

      expect(rows.pluck(:feature)).to include(:audio_transcription, :label_suggestion, :conversation_summary, :rewrite_message)
      expect(rows.pluck(:feature)).not_to include(:embeddings, :website_analysis)
      expect(rows).to all(include(operations: 0, units: 0))
      expect(rows.find { |row| row[:feature] == :audio_transcription }).to include(mode: :on_request, control: :audio_mode)
    end

    it 'gives reply suggestions their own row instead of hiding them in message rewrites' do
      AiUsageEvent.create!(account: account, bucket: 'internal', feature: 'reply_suggestion', model: 'm', provider: 'p',
                           usage_group_id: SecureRandom.uuid, units: 1, status: 'ok', created_at: Time.current)
      AiUsageEvent.create!(account: account, bucket: 'internal', feature: 'professional', model: 'm', provider: 'p',
                           usage_group_id: SecureRandom.uuid, units: 1, status: 'ok', created_at: Time.current)

      rows = described_class.new(account: account, period: period, bucket: 'internal', include_idle: true).build[:buckets]['internal']

      expect(rows.pluck(:feature)).to contain_exactly(:reply_suggestion, :rewrite_message)
      expect(rows.find { |row| row[:feature] == :reply_suggestion }).to include(mode: :on_request, units: 1, title: 'Suggest a reply')
    end

    it 'says documents are read again on their own, and where to turn it off, only when auto-sync is on' do
      account.enable_features!('captain_integration')
      docs = lambda do
        described_class.new(account: account, period: period, bucket: 'internal', include_idle: true)
                       .build[:buckets]['internal'].find { |row| row[:feature] == :document_faq_generation }
      end

      expect(docs.call).to include(description: 'Reads a document when you add it.', control: nil)
      account.enable_features!('captain_document_auto_sync')
      expect(docs.call[:description]).to include('read again on its own', 'Update web pages automatically')
      expect(docs.call[:control]).to eq(:assistant_settings)
    end

    it 'lists nothing that cannot run on this account, but keeps what already spent' do
      AiUsageEvent.create!(account: account, bucket: 'internal', feature: 'label_suggestion', model: 'm', provider: 'p',
                           usage_group_id: SecureRandom.uuid, units: 2, status: 'ok', created_at: Time.current)

      rows = described_class.new(account: account, period: period, bucket: 'internal', include_idle: true).build[:buckets]['internal']

      expect(rows.pluck(:feature)).to eq([:label_suggestion])
      expect(rows.first).to include(units: 2, mode: :auto, control: :integration)
    end

    it 'keeps tasks that are only listed when they spent, so the rows add up to the bag' do
      AiUsageEvent.create!(account: account, bucket: 'internal', feature: 'website_analyzer', model: 'm', provider: 'p',
                           usage_group_id: SecureRandom.uuid, units: 3, status: 'ok', created_at: Time.current)
      AiUsageEvent.create!(account: account, bucket: 'internal', feature: 'summary', model: 'm', provider: 'p',
                           usage_group_id: SecureRandom.uuid, units: 2, status: 'ok', created_at: Time.current)

      rows = described_class.new(account: account, period: period, bucket: 'internal', include_idle: true).build[:buckets]['internal']

      expect(rows.sum { |row| row[:units] }).to eq(5)
      expect(rows.find { |row| row[:feature] == :website_analysis }).to include(mode: :other, units: 3)
    end

    it 'shows notes with contact data, and Captain internals and follow-ups in one row each, keeping the sum' do
      { 'contact_notes' => 2, 'contact_attributes' => 3, 'summary' => 4, 'follow_up' => 1,
        'captain_overview_summary' => 2, 'assistant_action_classifier' => 1 }.each do |feature, units|
        AiUsageEvent.create!(account: account, bucket: 'internal', feature: feature, model: 'm', provider: 'p',
                             usage_group_id: SecureRandom.uuid, units: units, status: 'ok', created_at: Time.current)
      end

      rows = described_class.new(account: account, period: period, bucket: 'internal', include_idle: true).build[:buckets]['internal']
      features = rows.pluck(:feature)

      expect(features).to include(:contact_attributes, :captain_internal, :conversation_summary)
      expect(features).not_to include(:contact_notes, :assistant_summary, :action_classification, :follow_up)
      expect(rows.find { |row| row[:feature] == :contact_attributes }).to include(units: 5, title: 'Save contact notes')
      expect(rows.find { |row| row[:feature] == :conversation_summary }[:units]).to eq(5)
      expect(rows.sum { |row| row[:units] }).to eq(13)
    end

    it 'does not change the default answer' do
      rows = described_class.new(account: account, period: period).build[:buckets]['internal']

      expect(rows).to be_empty
    end
  end

  it 'counts workflow, review and screening events from the same turn as one Copilot unit' do
    group_id = SecureRandom.uuid
    %w[copilot_workflows copilot_review copilot_screening].each do |feature|
      AiUsageEvent.create!(account: account, bucket: 'copilot', feature: feature,
                           model: 'm', provider: 'p', usage_group_id: group_id, units: 1, status: 'ok', created_at: Time.current)
    end

    result = described_class.new(account: account, period: period).build

    expect(result[:buckets]['copilot']).to contain_exactly(
      include(feature: :copilot, operations: 1, units: 1)
    )
  end

  it 'counts the transcript of an audio and its included summary as one operation' do
    group_id = SecureRandom.uuid
    { 'audio_transcription' => 3, 'audio_review' => 0 }.each do |feature, units|
      AiUsageEvent.create!(account: account, bucket: 'internal', feature: feature,
                           model: 'm', provider: 'p', usage_group_id: group_id, units: units, status: 'ok', created_at: Time.current)
    end

    result = described_class.new(account: account, period: period).build

    expect(result[:buckets]['internal']).to contain_exactly(
      include(feature: :audio_transcription, name: 'Transcribe and review audio', operations: 1, units: 3)
    )
  end

  it 'has translated names for every group in English and Spanish' do
    feature_groups = described_class::FEATURE_GROUPS.values.uniq

    %i[en es].each do |locale|
      feature_groups.each do |feature_group|
        expect(I18n.t("captain.usage_breakdown.features.#{feature_group}", locale: locale))
          .not_to match(/translation missing/)
      end
    end
  end

  it 'returns an empty bucket list when no billing period exists' do
    expect(described_class.new(account: account, period: nil).build).to include(
      period_start: nil, period_end: nil, buckets: include('internal' => [])
    )
  end
end
