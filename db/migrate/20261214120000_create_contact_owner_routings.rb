class CreateContactOwnerRoutings < ActiveRecord::Migration[7.2]
  def change
    create_table :contact_owner_routings do |t|
      t.references :conversation, null: false, index: { unique: true }, foreign_key: true
      t.bigint :owner_id
      t.bigint :inbox_id, null: false
      t.uuid :token, null: false
      t.string :state, null: false
      t.datetime :expires_at
      t.timestamps
    end
    add_index :contact_owner_routings, [:state, :expires_at]
    add_index :contact_owner_routings, :owner_id
  end
end
