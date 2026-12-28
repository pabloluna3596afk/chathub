require 'rails_helper'
load Dir[Rails.root.join('db/migrate/*_add_calendar_booking_resources.rb')].sole

RSpec.describe AddCalendarBookingResources do
  let(:path) { Dir[Rails.root.join('db/migrate/*_add_calendar_booking_resources.rb')].sole }
  let(:migration) { described_class.new }

  it 'F-CIT-05 uses a new version after the unpublished original migration' do
    expect(File.basename(path).split('_').first.to_i).to be > 20_261_228_090_000
  end

  it 'F-CIT-05 avoids retaining the table DDL lock in a migration-wide transaction' do
    expect(migration.class.disable_ddl_transaction).to be(true)
  end

  it 'F-CIT-05 adds nullable event references without ordinary indexes or eager foreign-key validation' do
    adapter = migration.connection
    allow(adapter).to receive(:add_reference)
    allow(adapter).to receive(:add_foreign_key)
    allow(adapter).to receive(:add_column)
    migration.send(:add_event_references)
    [:calendar_service, :calendar_resource, :calendar_place].each do |relation|
      expect(adapter).to have_received(:add_reference).with('calendar_events', relation, index: false)
      table = relation == :calendar_place ? :calendar_resources : relation.to_s.pluralize
      options = { column: ["#{relation}_id", :account_id], primary_key: [:id, :account_id], validate: false }
      expect(adapter).to have_received(:add_foreign_key).with('calendar_events', table, **options)
    end
  end
end
