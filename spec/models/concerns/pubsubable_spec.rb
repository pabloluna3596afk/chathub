# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Pubsubable do
  missing_tokens = [nil, '', ' ']

  { ContactInbox => :contact_inbox, User => :user, SuperAdmin => :super_admin }.each do |model, factory|
    context "with #{model.name}" do
      let(:record) { create(factory) }

      missing_tokens.each do |missing_token|
        it "persists a token for a legacy #{missing_token.inspect} value without saving other changes" do
          record.update_column(:pubsub_token, missing_token) # rubocop:disable Rails/SkipsModelValidations
          record.reload
          original_timestamp = record.updated_at
          attribute = model == ContactInbox ? :source_id : :name
          original_value = record[attribute]
          record[attribute] = 'unsaved change'

          token = record.pubsub_token

          expect(token).to be_present
          persisted_record = record.class.find(record.id)
          expect(persisted_record).to have_attributes(pubsub_token: token, updated_at: original_timestamp)
          expect(persisted_record[attribute]).to eq(original_value)
          expect(record[attribute]).to eq('unsaved change')
          expect(record.will_save_change_to_pubsub_token?).to be(false)
        end
      end

      it 'returns the persisted winner when two instances read a missing token' do
        record.update_column(:pubsub_token, nil) # rubocop:disable Rails/SkipsModelValidations
        other_reader = model.find(record.id)

        token = record.pubsub_token

        expect(other_reader.pubsub_token).to eq(token)
        expect(record.reload.pubsub_token).to eq(token)
      end

      it 'keeps the database uniqueness constraint when a generated token collides' do
        existing_token = record.pubsub_token
        other_record = create(factory)
        other_record.update_column(:pubsub_token, nil) # rubocop:disable Rails/SkipsModelValidations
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
