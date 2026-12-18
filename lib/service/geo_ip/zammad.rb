# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

class Service::GeoIp::Zammad
  # A lookup within a caller's time gives up on an answer that the default timeouts would still
  #   get. Its failure is kept apart and briefly: the other lookups of the address ask again.
  TIMED_FAILURE_EXPIRES_IN = 5.minutes

  def self.location(address, timeout: nil)
    return {} if address == '127.0.0.1'
    return {} if address == '::1'

    # check cache
    cache_key = "zammadgeoip::#{address}"
    cache = ::Rails.cache.read(cache_key)
    return cache if cache
    return {} if timed_failure?(address, timeout)

    # do lookup
    host = 'https://geo.zammad.com'
    url  = "/lookup?ip=#{CGI.escape address}"
    data = {}
    begin
      response = UserAgent.get(
        "#{host}#{url}",
        {},
        {
          json:          true,
          verify_ssl:    true,
          open_timeout:  timeout,
          read_timeout:  timeout,
          total_timeout: timeout,
        }.compact,
      )
      if !response.success? && response.code.to_s !~ %r{^40.$}
        raise "#{response.code}/#{response.body}"
      end

      data = response.data

      # compat. map
      if data && data['country_code2']
        data['country_code'] = data['country_code2']
      end

      ::Rails.cache.write(cache_key, data, { expires_in: 90.days })
    rescue StandardError, Timeout::ExitException => e
      Rails.logger.error "#{host}#{url}: #{e.inspect}"
      store_failure(address, data, timeout)
    end
    data
  end

  def self.timed_failure?(address, timeout)
    timeout.present? && ::Rails.cache.read(timed_failure_cache_key(address)).present?
  end

  def self.store_failure(address, data, timeout)
    return ::Rails.cache.write(timed_failure_cache_key(address), true, { expires_in: TIMED_FAILURE_EXPIRES_IN }) if timeout

    ::Rails.cache.write("zammadgeoip::#{address}", data, { expires_in: 60.minutes })
  end

  def self.timed_failure_cache_key(address)
    "zammadgeoip::timed_failure::#{address}"
  end

  private_class_method :timed_failure?, :store_failure, :timed_failure_cache_key
end
