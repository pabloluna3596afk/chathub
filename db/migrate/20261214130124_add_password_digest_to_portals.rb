class AddPasswordDigestToPortals < ActiveRecord::Migration[7.2]
  def change
    add_column :portals, :password_digest, :string
  end
end
