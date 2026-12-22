# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

FactoryBot.define do
  factory :organization do
    sequence(:name) { |n| "TestOrganization#{n}" }
    created_by_id   { 1 }
    updated_by_id   { 1 }
    # Organizations were shared by default before the sharing modes, and existing specs rely on it.
    sharing_mode    { 'everyone' }

    Organization::SHARING_MODES.each do |mode|
      trait :"sharing_#{mode}" do
        sharing_mode { mode }
      end
    end
  end
end
