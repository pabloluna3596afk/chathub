class Shopify::Catalog < ApplicationRecord
  self.table_name = 'shopify_catalogs'

  belongs_to :account
  belongs_to :hook, class_name: 'Integrations::Hook'
  has_many :products, class_name: 'Shopify::CatalogProduct', dependent: :delete_all

  validates :generation, :shop_domain, presence: true
  validates :hook_id, uniqueness: true
  validates :sync_status, inclusion: { in: %w[idle queued syncing completed failed] }
  validate :installation_belongs_to_account

  def current_installation?(installation)
    installation.enabled? && hook_id == installation.id && account_id == installation.account_id &&
      generation == installation.settings['installation_generation'] && shop_domain == installation.reference_id
  end

  private

  def installation_belongs_to_account
    errors.add(:hook, 'must be a Shopify installation of this account') unless hook&.shopify? && hook.account_id == account_id
  end
end
