class Companies::VisibleContactsCount
  def self.call(companies, contacts)
    count = contacts.where('contacts.company_id = companies.id').reorder(nil).select('COUNT(*)').to_sql
    companies.select('companies.*', "(#{count}) AS contacts_count")
  end
end
