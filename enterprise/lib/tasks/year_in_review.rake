namespace :year_in_review do
  desc 'Precompute annual reviews for active accounts. Optional account_id limits the build to one account.'
  task :build, [:year, :account_id] => :environment do |_task, args|
    year = Integer(args[:year])
    accounts = args[:account_id] ? Account.active.where(id: Integer(args[:account_id])) : Account.active
    built = 0
    failures = []

    accounts.find_each do |account|
      key = "year_in_review_#{account.id}_#{year}"
      account.users.find_each do |user|
        data = YearInReviewBuilder.new(account: account, user: user, year: year).build
        user.with_lock { user.update!(ui_settings: (user.ui_settings || {}).merge(key => data)) }
        built += 1
      rescue StandardError => e
        failures << { account_id: account.id, user_id: user.id, error: e.class.name }
        Rails.logger.error("[YearInReview] account=#{account.id} user=#{user.id} error=#{e.class.name}")
      end
    end

    puts "Built #{built} reviews for #{year}; #{failures.size} failed."
    pp failures if failures.any?
    abort 'Some annual reviews could not be built.' if failures.any?
  end
end

namespace :year_in_review do
  desc 'Print aggregate annual-review statistics without customer content.'
  task :stats, [:year] => :environment do |_task, args|
    review_key = /\Ayear_in_review_\d+_#{Integer(args[:year])}\z/
    reviews = []
    User.find_each do |user|
      (user.ui_settings || {}).each { |key, review| reviews << review if key.match?(review_key) && review.is_a?(Hash) }
    end

    puts "#{reviews.size} reviews for #{args[:year]}"
    percentile_ranks = [10, 25, 50, 75, 90, 99]
    %w[total_conversations replies_sent private_notes_sent resolved_conversations busiest_day.count busiest_hour
       avg_first_response_seconds csat.total csat.average_rating csat.five_star_count].each do |metric|
      values = reviews.filter_map { |review| review.dig(*metric.split('.'))&.to_f }.sort
      next puts("#{metric}: no data") if values.empty?

      percentiles = percentile_ranks.map { |rank| "p#{rank} #{values[(rank / 100.0 * (values.size - 1)).round]}" }
      median = (values[(values.size - 1) / 2] + values[values.size / 2]) / 2
      puts "#{metric}: count #{values.size}, low #{values.first}, #{percentiles.join(', ')}, " \
           "median #{median}, mean #{(values.sum / values.size).round(1)}, high #{values.last}"
    end
  end
end
