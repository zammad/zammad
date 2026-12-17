# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

FactoryBot.define do
  factory :ai_analytics_run, class: 'AI::Analytics::Run' do
    identifier      { SecureRandom.uuid }
    ai_service_name { 'TestService' }

    # As written by an AI agent that was asked for a reason.
    trait :stated_reason_requested do
      after(:build) do |run|
        run.context = run.context.merge(AI::Analytics::Run::STATED_REASON_REQUESTED_KEY => true)
      end
    end

    trait :with_error do
      error do
        { message: 'some error' }
      end
    end
  end
end
