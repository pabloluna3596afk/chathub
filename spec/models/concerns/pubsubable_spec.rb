# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Pubsubable do
  [ContactInbox, User, SuperAdmin].each do |model|
    context "with #{model.name}" do
      let(:record) { model == ContactInbox ? create(:contact_inbox) : create(:user, type: model.name) }

      [nil, '', ' '].each do |missing_token|
        it "persists a token for a legacy #{missing_token.inspect} value without saving other changes" do
          record.update_column(:pubsub_token, missing_token)
          original_timestamp = record.updated_at
          attribute = model == ContactInbox ? :source_id : :name
          original_value = record[attribute]
          record[attribute] = 'unsaved change'

          token = record.pubsub_token

          expect(token).to be_present
          expect(record.class.find(record.id)).to have_attributes(pubsub_token: token, attribute => original_value, updated_at: original_timestamp)
          expect(record[attribute]).to eq('unsaved change')
          expect(record.will_save_change_to_pubsub_token?).to be(false)
        end
      end

      it 'returns the persisted winner when two instances read a missing token' do
        record.update_column(:pubsub_token, nil)
        other_reader = model.find(record.id)

        token = record.pubsub_token

        expect(other_reader.pubsub_token).to eq(token)
        expect(record.reload.pubsub_token).to eq(token)
      end

      it 'keeps the database uniqueness constraint when a generated token collides' do
        existing_token = record.pubsub_token
        other_record = model == ContactInbox ? create(:contact_inbox) : create(:user, type: model.name)
        other_record.update_column(:pubsub_token, nil)
        allow(model).to receive(:generate_unique_secure_token).and_return(existing_token)

        expect { other_record.pubsub_token }.to raise_error(ActiveRecord::RecordNotUnique)
      end

      it 'does not generate or persist a token when reading an unsaved record' do
        record = model.new
        expect(record.pubsub_token).to be_nil
        expect(record).to be_new_record
      end
    end
  end
end
