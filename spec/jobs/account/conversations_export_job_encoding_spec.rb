require 'rails_helper'
require 'zip'

RSpec.describe Account::ConversationsExportJob do
  let(:account) { create(:account) }
  let(:text) { '=Nutrición Muñoz 😀 日本' }

  around do |example|
    original = Encoding.default_internal
    Encoding.default_internal = Encoding::UTF_8
    example.run
  ensure
    Encoding.default_internal = original
  end

  formats = %w[csv xlsx]
  [Account::ContactsExportJob, described_class].each do |job_class|
    formats.each do |format|
      it "preserves multilingual text and formula protection for #{job_class} in #{format}" do
        job = job_class.new
        job.instance_variable_set(:@account, account)
        job.instance_variable_set(:@format, format)
        job.send(:attach_export_file, ['name'], [[text]])
        attachment = job_class == Account::ContactsExportJob ? account.contacts_export : account.conversations_export
        data = attachment.download
        if format == 'csv'
          rows = CSV.parse(data.force_encoding('UTF-8').delete_prefix("\uFEFF"), headers: true)
          expect(rows['name']).to eq(["'#{text}"])
        else
          Zip::File.open_buffer(data) do |zip|
            sheet = Nokogiri::XML(zip.read('xl/worksheets/sheet1.xml')).remove_namespaces!
            expect(sheet.at_xpath('//sheetData/row[2]/c[1]').text).to eq("'#{text}")
            expect(sheet.xpath('//f')).to be_empty
          end
        end
      end
    end
  end
end
