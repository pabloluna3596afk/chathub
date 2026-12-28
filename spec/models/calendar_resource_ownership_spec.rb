require 'rails_helper'

RSpec.describe CalendarResource do
  let(:account) { create(:account) }
  let(:foreign_account) { create(:account) }
  let(:connection) { create(:calendar_connection, account: account) }
  let(:calendar) { connection.connection_calendars.create!(account: account, external_id: 'main', is_enabled: true) }
  let(:resource) { account.calendar_resources.create!(name: 'Doctor', kind: 'external', calendar_connection_calendar: calendar) }
  let(:service) { account.calendar_services.create!(name: 'Visit', duration_minutes: 30) }

  it 'validates all new ownership boundaries without depending on the controller' do
    expect(described_class.new(account: foreign_account, name: 'Bad', kind: 'external', calendar_connection_calendar: calendar)).not_to be_valid
    expect(CalendarServiceResource.new(account: foreign_account, calendar_service: service, calendar_resource: resource)).not_to be_valid
    expect(CalendarEvent.new(account: foreign_account, calendar_connection: connection, external_calendar_id: 'main', google_event_id: 'bad',
                             calendar_service: service, calendar_resource: resource, calendar_place: resource)).not_to be_valid
    expect(CalendarConnectionCalendar.new(account: foreign_account, calendar_connection: connection, external_id: 'bad')).not_to be_valid
  end

  it 'also rejects bypassed resource and membership writes at the database boundary' do
    resource
    service
    foreign_account
    expect do
      described_class.transaction(requires_new: true) do
        resource.update_columns(account_id: foreign_account.id) # rubocop:disable Rails/SkipsModelValidations
      end
    end.to raise_error(ActiveRecord::InvalidForeignKey)
    expect do
      CalendarServiceResource.transaction(requires_new: true) do
        CalendarServiceResource.insert_all!([{ account_id: foreign_account.id, calendar_service_id: service.id, calendar_resource_id: resource.id }]) # rubocop:disable Rails/SkipsModelValidations
      end
    end.to raise_error(ActiveRecord::InvalidForeignKey)
  end

  it 'allows a user only for a team resource belonging to that account' do
    foreign_user = create(:user, account: foreign_account)
    resource.assign_attributes(user: foreign_user, kind: 'team')
    expect(resource).not_to be_valid
    resource.assign_attributes(user: create(:user, account: account), kind: 'external')
    expect(resource).not_to be_valid
    resource.kind = 'team'
    expect(resource).to be_valid
  end

  it 'detaches an optional team user when membership is removed, preserving the person' do
    user = create(:user, account: account)
    resource.update!(kind: 'team', user: user)
    account.account_users.find_by!(user_id: user.id).destroy!
    expect(resource.reload.user_id).to be_nil
    expect(account.calendar_resources.count).to eq(1)
  end

  it 'preserves the resource calendar and type after a historical appointment has used it' do
    connection.calendar_events.create!(account: account, external_calendar_id: 'main', google_event_id: 'past', calendar_resource: resource,
                                       start_at: 2.days.ago, end_at: 2.days.ago + 30.minutes)
    other = connection.connection_calendars.create!(account: account, external_id: 'other', is_enabled: true)
    expect(resource.update(calendar_connection_calendar: other)).to be(false)
    resource.reload
    expect(resource.update(kind: 'place')).to be(false)
  end
end
