# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

# Argon2 is slow on purpose (about 100 ms per hash), and specs create many users with the same
#   password. Each distinct password is hashed only once per process. Specs of PasswordHash, and
#   examples marked real_password_hash: true, get a fresh hash with its own salt every time.
module ZammadPasswordHashMemo
  # For the whole process, so the threads of the app server follow the example as well.
  mattr_accessor :real_hashes, default: false

  def crypt(password)
    return super if ZammadPasswordHashMemo.real_hashes

    (spec_hashes[[secret, password]] ||= super.freeze).dup
  end

  private

  def spec_hashes
    @spec_hashes ||= {}
  end
end

PasswordHash.singleton_class.prepend(ZammadPasswordHashMemo)

RSpec.configure do |config|
  config.define_derived_metadata(described_class: PasswordHash) do |metadata|
    metadata[:real_password_hash] = true
  end

  config.around(real_password_hash: true) do |example|
    ZammadPasswordHashMemo.real_hashes = true
    example.run
  ensure
    ZammadPasswordHashMemo.real_hashes = false
  end
end
