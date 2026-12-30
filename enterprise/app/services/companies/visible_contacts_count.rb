class Companies::VisibleContactsCount
  def self.call(companies, contacts)
    count = contacts.where('contacts.company_id = companies.id').reorder(nil).select('COUNT(*)').to_sql
    columns = Company.column_names.excluding('contacts_count').map { |name| Company.arel_table[name] }
    companies.select(*columns, "(#{count}) AS contacts_count")
  end
end
