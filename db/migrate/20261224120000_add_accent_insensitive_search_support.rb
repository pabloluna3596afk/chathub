class AddAccentInsensitiveSearchSupport < ActiveRecord::Migration[8.0]
  disable_ddl_transaction!

  def up
    # Help center articles search with PostgreSQL full text, which needs it to ignore accents.
    enable_extension 'unaccent'

    without_statement_timeout do
      # An interrupted concurrent build leaves an invalid index behind, so a retry starts from scratch.
      remove_company_name_index
      add_index :contacts,
                "(additional_attributes ->> 'company_name') gin_trgm_ops",
                name: :index_contacts_on_company_name_trgm,
                using: :gin,
                algorithm: :concurrently
    end
  end

  def down
    without_statement_timeout { remove_company_name_index }
    disable_extension 'unaccent'
  end

  private

  def remove_company_name_index
    remove_index :contacts, name: :index_contacts_on_company_name_trgm, algorithm: :concurrently, if_exists: true
  end

  # The app cuts every statement after 14 seconds, and the build can take longer with many contacts.
  def without_statement_timeout
    previous = select_value('SHOW statement_timeout')
    execute 'SET statement_timeout = 0'
    yield
  ensure
    execute "SET statement_timeout = #{quote(previous)}" if previous
  end
end
