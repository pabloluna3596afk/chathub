# Lets Devise mail subjects use the installation name: "Confirm your email for %{brand_name}".
# Locales whose subject has no placeholder are unaffected.
module DeviseMailerBrandSubject
  private

  def subject_for(key)
    brand_name = GlobalConfig.get('BRAND_NAME')['BRAND_NAME'].presence || 'ChatHub'
    I18n.t(:"#{devise_mapping.name}_subject", scope: [:devise, :mailer, key],
                                              default: [:subject, key.to_s.humanize], brand_name: brand_name)
  end
end

Rails.application.config.to_prepare do
  Devise::Mailer.prepend(DeviseMailerBrandSubject) unless Devise::Mailer.ancestors.include?(DeviseMailerBrandSubject)
end
