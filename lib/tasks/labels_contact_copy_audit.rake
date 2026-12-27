namespace :labels do
  desc 'Read-only aggregate of configurations potentially affected by stopping contact label copying'
  task audit_contact_copy: :environment do
    ActiveRecord::Base.transaction do
      ActiveRecord::Base.connection.execute('SET TRANSACTION READ ONLY')
      puts JSON.generate(
        provenance_available: false,
        contact_condition_switch_candidates_require_manual_review: true,
        includes_inactive: true,
        candidates_include_explicit_writers: true,
        external_consumers_not_discoverable: true,
        captain_free_text_requires_manual_review: true
      )
      Account.find_each { |account| puts JSON.generate(Labels::ContactCopyAudit.new(account).perform) }
    end
  end
end
