class Api::V2::Accounts::YearInReviewsController < Api::V1::Accounts::BaseController
  def show
    year = params[:year] || 2026
    cache_key = "year_in_review_#{Current.account.id}_#{year}"

    cached_data = Current.user.ui_settings&.dig(cache_key)

    if cached_data.present?
      render json: cached_data
    else
      head :not_found
    end
  end
end
