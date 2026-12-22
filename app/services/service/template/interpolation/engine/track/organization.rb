# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

class Service::Template::Interpolation::Engine::Track::Organization < Service::Template::Interpolation::Engine::Track
  def self.klass
    'Organization'
  end

  def self.functions
    super + %w[shared]
  end
end
