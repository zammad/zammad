# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

class RestoreDatetimePrecision < ActiveRecord::Migration[8.1]
  # A fresh system has these at a precision of 3. Updated systems can have them
  # at 6, where Rails ignored limit: 3, or without a precision, where older
  # migrations set none.
  COLUMNS = {
    import_jobs:                     %w[created_at updated_at],
    ldap_sources:                    %w[created_at updated_at],
    public_links:                    %w[created_at updated_at],
    user_overview_sortings:          %w[created_at updated_at],
    user_two_factor_preferences:     %w[created_at updated_at],
    pgp_keys:                        %w[created_at updated_at],
    ssl_certificates:                %w[created_at updated_at],
    system_reports:                  %w[created_at updated_at],
    failed_emails:                   %w[created_at updated_at],
    tokens:                          %w[expires_at],
    ai_stored_results:               %w[created_at updated_at],
    ai_agents:                       %w[created_at updated_at],
    ai_analytics_runs:               %w[created_at updated_at],
    ai_analytics_usages:             %w[created_at updated_at],
    recent_closes:                   %w[created_at updated_at],
    ticket_daily_event_locks:        %w[created_at updated_at],
    online_notification_standalones: %w[created_at updated_at],
    audit_logs:                      %w[created_at updated_at],
    ai_provider_connections:         %w[created_at updated_at],
    ai_feature_providers:            %w[created_at updated_at],
    push_subscriptions:              %w[created_at updated_at],
    ai_mcp_confirmations:            %w[expires_at consumed_at created_at updated_at],
    oauth_applications:              %w[created_at updated_at],
    oauth_access_grants:             %w[created_at revoked_at],
    oauth_access_tokens:             %w[created_at revoked_at],
  }.freeze

  def up
    # return if it's a new setup
    return if !Setting.exists?(name: 'system_init_done')

    COLUMNS.each do |table, names|
      affected = columns(table).select { |column| names.include?(column.name) && column.precision != 3 }
      next if affected.empty?

      # One statement per table, because lowering the precision rewrites the table.
      change_table table, bulk: true do |t| # rubocop:disable Zammad/ExistsResetColumnInformation
        affected.each { |column| t.change column.name, :datetime, precision: 3 }
      end
    end

    reset_models
  end

  private

  def reset_models
    (Models.all.keys + [Doorkeeper::Application, Doorkeeper::AccessGrant, Doorkeeper::AccessToken])
      .select { |model| COLUMNS.key?(model.table_name.to_sym) }
      .each(&:reset_column_information)
  end
end
