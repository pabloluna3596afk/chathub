## we had instances where after copy pasting the schedule block,
## the dev forgets to changes the schedule key,
## this would break some of the scheduled jobs with out explicit errors
require 'rails_helper'

RSpec.context 'with valid schedule.yml' do
  it 'checks expiring plan exceptions every minute on the scheduled jobs queue' do
    schedule = YAML.safe_load(ERB.new(Rails.root.join('config/schedule.yml').read).result)

    expect(schedule.fetch('plan_feature_overrides_expiry_job')).to include(
      'cron' => '* * * * *', 'class' => 'Plans::ExpireAccountFeatureOverridesJob', 'queue' => 'scheduled_jobs'
    )
    expect(Plans::ExpireAccountFeatureOverridesJob.new.queue_name).to eq('scheduled_jobs')
  end

  it 'does not have duplicates' do
    file = Rails.root.join('config/schedule.yml')
    schedule_keys = []
    invalid_line_starts = [' ', '#', "\n"]
    # couldn't figure out a proper solution with yaml.parse
    # so the rudementary solution is to read the file and parse it
    # check for duplicates in the array
    File.open(file).each do |f|
      f.each_line do |line|
        next if invalid_line_starts.include?(line[0])

        schedule_keys << line.split(':')[0]
      end
    end
    # ensure that no duplicates exist
    expect(schedule_keys.count).to eq(schedule_keys.uniq.count)
  end
end
