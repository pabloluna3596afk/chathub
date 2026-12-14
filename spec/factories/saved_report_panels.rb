# frozen_string_literal: true

FactoryBot.define do
  factory :saved_report_panel do
    account
    association :created_by, factory: :user
    sequence(:name) { |n| "Report panel #{n}" }
    date_preset { 'last_7_days' }
    business_hours { false }
    favorite { false }
    filters { [] }
    schema_version { 2 }
    timezone { Reports::PanelDateRange.timezone(account).tzinfo.name }
    widgets do
      [
        {
          'id' => 'w_metric_1',
          'type' => 'block',
          'title' => 'Conversations',
          'filter_scope' => 'panel',
          'date_basis' => 'event',
          'block' => { 'kind' => 'number', 'data_source' => 'conversations', 'calculation' => 'conversations_count',
                       'color' => 'blue', 'format' => 'auto', 'decimals' => 0, 'auto_title' => false }
        }
      ]
    end
  end
end
