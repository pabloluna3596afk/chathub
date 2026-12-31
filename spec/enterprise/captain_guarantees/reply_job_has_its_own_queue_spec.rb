require 'rails_helper'

# rubocop:disable RSpec/DescribeMethod, RSpec/SpecFilePathFormat
# The job that answers a customer does not wait behind everything else in the shared «default» queue, and neither do
# its retries or the jobs the watchdogs schedule for it.
RSpec.describe Captain::Conversation::ResponseBuilderJob, 'queue' do
  it 'lands in the high queue when a customer writes' do
    captain_whatsapp_setup
    use_fake_model { |_history, _call| 'Hola' }
    customer_writes('Hola')

    job = enqueued_jobs.find { |item| item['job_class'] == described_class.name }
    expect(job['queue_name']).to eq('high')
  end

  it 'is not in the generic default queue that other jobs share' do
    Rails.application.eager_load!
    shared = ApplicationJob.descendants.count { |klass| klass.new.queue_name == 'default' }

    expect(described_class.new.queue_name).to eq('high')
    expect(shared).to be > 1
  end

  it 'keeps the same queue when a watchdog schedules the reply again' do
    captain_whatsapp_setup
    use_fake_model { |_history, _call| 'Hola' }
    customer_writes('Hola')
    enqueued_jobs.clear
    message = gx_conversation.messages.incoming.last

    Captain::Conversation::ResponseSchedulerService.new(message: message).reschedule

    expect(enqueued_jobs.pluck('queue_name')).to eq(['high'])
  end
end
# rubocop:enable RSpec/DescribeMethod, RSpec/SpecFilePathFormat
