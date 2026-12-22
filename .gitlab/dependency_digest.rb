#!/usr/bin/env ruby
# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

# Posts a digest of dependency updates via webhook.
#
# Data sources:
#   1. Merged GitLab MRs with the label "dependencies" (Renovate, updatecli)
#      including the release notes Renovate embeds in MR bodies.
#   2. A diff of the monitored lockfiles over the same period, which also
#      catches transitive updates that never appear in an MR title.
#   3. OSV.dev advisories for every changed or added package (old and new
#      version), giving complete security coverage.
#   4. GitHub release notes, fetched selectively for transitive major updates,
#      new packages and OSV-flagged packages.
#
# All of this is assembled into a structured report, which is condensed into an
# impact-ranked digest; if that fails, a mechanical fallback digest is composed
# instead. Whenever the digest is degraded like that (LLM unreachable or not
# configured), the post carries a footnote saying so; a failed OSV lookup is
# reported as an incomplete advisory check, never as a clean one. Both make the
# script exit with code 2, which the CI job maps to "passed with warnings".
# The result is posted to an incoming webhook as an attachment whose color works
# as a traffic light: red when an advisory affects a version now in use, yellow
# when there are no security findings but major version jumps that deserve a
# look, green otherwise.
#
# Usage:
#   ruby .gitlab/dependency_digest.rb [--since DAYS] [--dry-run] [--payload] [--no-llm]
#
# Environment:
#   CI_API_V4_URL           GitLab API base URL (default: derived from the origin remote)
#   CI_PROJECT_ID           GitLab project id or URL-encoded path (default: derived from the origin remote)
#   GITLAB_API_TOKEN        GitLab token with read_api scope (falls back to RENOVATE_TOKEN)
#   DEPENDENCY_DIGEST_WEBHOOK_URL  Incoming webhook (required unless --dry-run)
#   LLM_API_URL             Zammad AI service base URL, e.g. https://ai.zammad.com; must use https, plain http
#                           is accepted only for localhost, 127.0.0.1 and ::1
#   LLM_API_KEY             token sent as bearer token (default: ZAMMAD_AI_TOKEN)
#   ZAMMAD_AI_TOKEN         Zammad AI service token, used when LLM_API_KEY is not set
#   LLM_MODEL               optional models in order of preference, comma-separated; the first one the API offers
#                           is used - without it, the newest offered model that is no embedding model
#   GITHUB_TOKEN            optional, raises the GitHub API rate limit for release notes

require 'json'
require 'net/http'
require 'optparse'
require 'time'
require 'uri'

class DependencyDigest
  GITLAB_API_URL     = ENV.fetch('CI_API_V4_URL', nil) # derived from the origin remote if unset
  GITLAB_PROJECT_ID  = ENV.fetch('CI_PROJECT_ID', nil) # dito, as URL-encoded project path
  GITLAB_TOKEN       = (ENV['GITLAB_API_TOKEN'] || ENV.fetch('RENOVATE_TOKEN', nil))&.strip
  MSG_MAX = 15_000 # post limit is 16383 chars, leave headroom.
  # Chars of report handed to the model - about 10k tokens, so that the report, the model's thinking
  #   and the answer fit a common context window. Release notes are shortened to fit, see #build_report.
  LLM_INPUT_MAX      = 40_000
  NOTE_LIMITS        = [2_000, 1_200, 800, 500, 300, 0].freeze # chars per release note, tried in order
  NOTABLE_LINE       = %r{breaking|security|vulnerab|deprecat|CVE-|GHSA-}i
  FALLBACK_HIGHLIGHTS_MAX = 8
  FALLBACK_LINE_MAX       = 160
  GITHUB_FETCH_MAX   = 15 # release note lookups per run
  VERSION_KEYS       = %i[from to].freeze
  ATTACHMENT_COLORS  = { alert: '#d24b4e', warning: '#f0b429', ok: '#3db887' }.freeze
  LLM_API_URL = ENV.fetch('LLM_API_URL', '') # no default - unset means a degraded, mechanical digest
  LLM_API_KEY = [ENV.fetch('LLM_API_KEY', ''), ENV.fetch('ZAMMAD_AI_TOKEN', '')].map(&:strip).find { |token| !token.empty? }.to_s
  LLM_OPENAI_PATH = '/api/v1/open-ai'.freeze # the service's OpenAI-compatible API
  LLM_MODELS = ENV.fetch('LLM_MODEL', '').split(',').map(&:strip).reject(&:empty?)
  EMBEDDING_MODEL = %r{embed|bge}i # the model list does not say what a model can do, only its name does
  EXIT_DEGRADED = 2 # digest was posted, but degraded: without the AI summary or with an incomplete advisory check
  LLM_TIMEOUT = Integer(ENV.fetch('LLM_TIMEOUT', '900')) # seconds, the model thinks before it answers
  NOTEWORTHY_JUMPS = %i[major added].freeze # get release notes fetched

  LOCKFILES = {
    'Gemfile.lock'                      => { parser: :parse_gemfile_lock, ecosystem: 'RubyGems' },
    'pnpm-lock.yaml'                    => { parser: :parse_pnpm_lock, ecosystem: 'npm' },
    # The chat widget is excluded from Renovate (public/**), so lockfile
    # changes there only ever happen manually - surface them here.
    'public/assets/chat/pnpm-lock.yaml' => { parser: :parse_pnpm_lock, ecosystem: 'npm' },
  }.freeze

  SYSTEM_PROMPT = <<~PROMPT.freeze
    You are generating the weekly dependency update digest for the Zammad development
    team's chat channel. Zammad is a Ruby on Rails backend with a Vue +
    TypeScript frontend (Vite, Tiptap editor, GraphQL, pnpm) and RSpec/Capybara tests.

    The input is a structured markdown report with four sections:
      1. Security advisories (OSV, complete coverage of all changed packages)
      2. Direct updates (merged MRs, with release notes mined by Renovate)
      3. Transitive major updates & new packages (release notes fetched from GitHub)
      4. Remaining transitive changes (version bumps only)

    Produce a compact chat post in markdown, under 1500 characters, with exactly this
    structure. Every bullet is a single line of at most 200 characters.

    #### :package: Dependency digest <date range from the input>
    One overview sentence: number of merged MRs, number of independent projects
    changed (group monorepo families before counting), and the security status.

    **:rotating_light: Security** - always present. One bullet per advisory with
    package, advisory id, and whether the update fixed it or the new version is
    affected. Advisories come from section 1 and from advisory ids (GHSA-..., CVE-...)
    that the release notes in sections 2 and 3 name as fixed. If section 1 says the
    check is incomplete, add the line "Advisory check incomplete - OSV.dev could not
    be queried." and never claim that no advisories affect the packages. Without any
    advisories after a complete check, exactly one line: "No known advisories affect
    any changed package."

    **:warning: Worth checking** - at most 5 bullets: breaking changes, deprecations
    and behavior changes that plausibly affect this codebase. One bullet per item:
    **project** `old` -> `new` (MR link if available) - what changed, and what a
    developer should check. Judge relevance against the Zammad stack described
    above; skip changes to APIs Zammad cannot plausibly use.

    **:eyes: Notable** - at most 3 bullets: new packages appearing in the lockfiles
    (always list these), major version jumps, and genuinely interesting features
    or fixes. Same bullet format.

    **Routine** - exactly one line collapsing everything else into counts, e.g.
    "Plus N minor and M patch-level transitive bumps across P projects - nothing
    noteworthy."

    Rules:
    - Group monorepo families and per-platform binaries as one item: all @tiptap/*
      packages are "Tiptap (39 packages)", @oxfmt/binding-* is "oxfmt".
    - Rank by impact on this codebase, never by version-jump size or input order.
    - State only what the input supports. If release notes are missing for an item
      you must mention, say so and include the diff link from the input. Never
      infer what "probably" changed from a version number.
    - Keep MR references like !13970 verbatim so the chat tool autolinks them.
    - Omit an empty "Worth checking" or "Notable" section entirely; never pad.
    - Complete sentences, no filler, no closing remarks.
  PROMPT

  def initialize(since_days:, dry_run: false, payload_only: false, no_llm: false)
    @since        = Time.now.utc - (since_days * 86_400)
    @dry_run      = dry_run
    @payload_only = payload_only
    @no_llm       = no_llm
  end

  def run
    mrs        = fetch_dependency_mrs
    lock_diffs = lockfile_changes
    changes    = normalize_changes(lock_diffs, mrs)
    advisories = osv_findings(changes)
    notes      = fetch_release_notes(interesting_changes(changes, advisories))
    report     = build_report(mrs, changes, advisories, notes)

    if @payload_only
      puts report
      return
    end

    ai_text = llm_digest(report)
    message = [ai_text || fallback_digest(mrs, changes, advisories), *degradation_notes(ai_digest: !ai_text.nil?)].join("\n\n")
    message = "#{message[0, MSG_MAX]}\n\n_(truncated)_" if message.length > MSG_MAX

    if @dry_run
      puts message
    else
      post_to_webhook(message, status: digest_status(changes, advisories))
    end

    exit EXIT_DEGRADED if degraded?
  end

  private

  def date_range
    "#{@since.strftime('%Y-%m-%d')} -> #{Time.now.utc.strftime('%Y-%m-%d')}"
  end

  # Footnotes for a degraded post. Which endpoint, model or error was involved is infrastructure
  # detail and stays in the job log. Intentionally skipping the LLM (--no-llm) is not a degradation.
  # The mechanical digest states an incomplete advisory check in its security section already;
  # an AI digest only does so if the model follows the prompt.
  def degradation_notes(ai_digest:)
    notes = []
    notes << '_:warning: This digest was generated without AI summarization._' if @llm_failure
    notes << '_:warning: The advisory check is incomplete - OSV.dev could not be queried._' if @osv_failure && ai_digest
    notes
  end

  # Degraded runs (mechanical fallback, incomplete advisory check) exit with EXIT_DEGRADED so the
  # CI job shows "passed with warnings"; the reason is only in the job log.
  def degraded?
    !@llm_failure.nil? || !@osv_failure.nil?
  end

  # :alert   - an advisory affects a version that is now in use
  # :warning - no security findings, but major version jumps worth checking, or the advisory
  #            check is incomplete
  # :ok      - routine updates only
  def digest_status(changes, advisories)
    return :alert   if advisories.any? { |finding| finding[:status] == :affected }
    return :warning if @osv_failure || changes.any? { |change| change[:jump] == :major }

    :ok
  end

  #
  # GitLab: merged MRs with label "dependencies"
  #

  def fetch_dependency_mrs
    mrs = gitlab_get('merge_requests', state: 'merged', labels: 'dependencies', updated_after: @since.iso8601, per_page: 100)
    mrs
      .select { |mr| Time.parse(mr['merged_at']) >= @since } # rubocop:disable Rails/TimeZone
      .sort_by { |mr| mr['merged_at'] }
      .map     { |mr| parse_mr(mr) }
  end

  def parse_mr(merge_request)
    {
      iid:      merge_request['iid'],
      title:    merge_request['title'].delete_prefix('Maintenance: '),
      url:      merge_request['web_url'],
      packages: parse_renovate_table(merge_request['description'].to_s),
      notes:    parse_release_notes(merge_request['description'].to_s),
    }
  end

  # Renovate MR bodies contain a table like:
  #   | [vue-tsc](https://...) | [`^3.3.9` -> `^3.3.10`](https://...) | ...
  def parse_renovate_table(description)
    description.each_line.filter_map do |line|
      next if !line.start_with?('| [')

      package = line[%r{\A\|\s*\[([^\]]+)\]}, 1]
      change  = line.match(%r{`([^`]+)`\s*(?:→|->)\s*`([^`]+)`})
      next if !package || !change

      { name: package.gsub('&#8203;', ''), from: change[1], to: change[2] }
    end
  end

  # Renovate embeds changelog excerpts as <details> blocks below "### Release Notes".
  def parse_release_notes(description)
    section = description[%r{^### Release Notes.*\z}m]
    return [] if !section

    section.scan(%r{<details>\s*<summary>(.*?)</summary>(.*?)</details>}m).map do |summary, body|
      { source: summary.gsub('&#8203;', '').strip, text: strip_markup(body) }
    end
  end

  def strip_markup(text)
    text
      .gsub(%r{</?[a-z][^>]*>}i, '')
      .gsub('&#8203;', '')
      .gsub(%r{^\s*\[!\[.*$}, '') # badge images
      .gsub(%r{\n{3,}}, "\n\n")
      .strip
  end

  #
  # Lockfile diff: catches transitive updates as well
  #

  def lockfile_changes
    base = `git rev-list -1 --before="#{@since.iso8601}" HEAD`.strip
    if base.empty?
      warn 'No commit older than the comparison window in the checkout (GIT_DEPTH too small?) - skipping the lockfile diff'
      return {}
    end

    LOCKFILES.filter_map do |file, config|
      old_content = `git show #{base}:#{file} 2>/dev/null`
      next if old_content.empty?

      diff = diff_versions(send(config[:parser], old_content), send(config[:parser], File.read(file)))
      next if diff.values.all?(&:empty?)

      [file, diff]
    end.to_h
  end

  # The parsers map each name to the list of its installed versions - a lockfile
  #   can pin the same package at several versions at once. Dropped and gained
  #   versions of a name are paired up (lowest with lowest) into from -> to
  #   changes; a surplus on either side is a version that was added to or
  #   removed from the tree alongside one that is still installed, not a jump.
  def diff_versions(old_versions, new_versions)
    diff = { changed: [], added: [], removed: [] }

    (old_versions.keys | new_versions.keys).each do |name|
      dropped = sort_versions((old_versions[name] || []) - (new_versions[name] || []))
      gained  = sort_versions((new_versions[name] || []) - (old_versions[name] || []))

      pair_count = [dropped.size, gained.size].min
      pair_count.times { |i| diff[:changed] << { name: name, from: dropped[i], to: gained[i] } }
      gained[pair_count..].each  { |version| diff[:added]   << { name: name, to: version } }
      dropped[pair_count..].each { |version| diff[:removed] << { name: name, from: version } }
    end

    diff
  end

  def sort_versions(versions)
    versions.sort_by do |version|
      normalized = version.tr('-', '.')
      Gem::Version.correct?(normalized) ? Gem::Version.new(normalized) : Gem::Version.new('0')
    end
  end

  def parse_gemfile_lock(content)
    in_gem_specs = false
    content.each_line.with_object({}) do |line, result|
      in_gem_specs = true  if line.start_with?('GEM')
      in_gem_specs = false if line.match?(%r{\A[A-Z]}) && !line.start_with?('GEM')
      next if !in_gem_specs

      name, version = line.match(%r{\A    (\S+) \(([^)]+)\)\s*\z})&.captures
      (result[name] ||= []) << version if name
    end
  end

  def parse_pnpm_lock(content)
    section = content[%r{^packages:\n(.*?)(?=^\S|\z)}m]
    return {} if !section

    section.each_line.with_object({}) do |line, result|
      key = line.match(%r{\A  '?([^':\s]+)'?:\s*\z})&.captures&.first
      next if !key

      at = key.rindex('@')
      next if !at || at.zero?

      (result[key[0...at]] ||= []) << key[(at + 1)..]
    end
  end

  #
  # Normalized change list (one entry per changed/added package)
  #

  def normalize_changes(lock_diffs, mrs)
    direct = mrs.flat_map { |mr| mr[:packages].map { |package| package[:name] } }.to_set

    lock_diffs.flat_map do |file, diff|
      ecosystem = LOCKFILES[file][:ecosystem]
      entries   = diff[:changed].map { |change| change.merge(kind: :changed) } +
                  diff[:added].map { |change| change.merge(kind: :added) }
      entries.map do |change|
        change.merge(
          ecosystem: ecosystem,
          direct:    direct.include?(change[:name]),
          jump:      change[:kind] == :added ? :added : semver_jump(change[:from], change[:to])
        )
      end
    end
  end

  def semver_jump(from, to)
    from_parts = from.to_s.split('.').map(&:to_i)
    to_parts   = to.to_s.split('.').map(&:to_i)
    return :major if to_parts[0] != from_parts[0]
    return :minor if to_parts[1] != from_parts[1]

    :patch
  end

  #
  # OSV.dev: advisories for old and new versions of every change
  #

  def osv_findings(changes)
    queries = changes.flat_map do |change|
      VERSION_KEYS.filter_map do |key|
        next if !change[key]

        { package: { name: change[:name], ecosystem: change[:ecosystem] }, version: change[key].to_s }
      end
    end
    return [] if queries.empty?

    response = Net::HTTP.post(URI('https://api.osv.dev/v1/querybatch'), { queries: queries }.to_json, 'Content-Type' => 'application/json')
    raise "HTTP #{response.code}" if !response.is_a?(Net::HTTPSuccess)

    collect_osv_findings(changes, queries, osv_vulns_by_query(response.body, queries.size))
  rescue => e
    @osv_failure = "#{e.class}: #{e.message}"[0, 120]
    warn "OSV lookup failed (#{@osv_failure}), the advisory check is incomplete"
    []
  end

  # Only a result for every query counts as a complete check. A result with a next page token
  #   holds just the first part of the advisories of its package.
  def osv_vulns_by_query(body, query_count)
    results = JSON.parse(body)['results']
    raise 'malformed response (no results list)' if !results.is_a?(Array)
    raise "incomplete response (#{results.size} results for #{query_count} queries)" if results.size != query_count
    raise 'malformed response (result is no object)' if !results.all?(Hash)
    raise 'incomplete response (paginated result)' if results.any? { |result| result['next_page_token'] }

    results.map { |result| osv_vuln_ids(result['vulns']) }
  end

  # OSV leaves out "vulns" for a package without advisories.
  def osv_vuln_ids(vulns)
    return [] if vulns.nil?
    raise 'malformed response (vulns is no list)' if !vulns.is_a?(Array)

    vulns.map do |vuln|
      id = vuln['id'] if vuln.is_a?(Hash)
      raise 'malformed response (advisory without id)' if !id.is_a?(String) || id.empty?

      id
    end
  end

  def collect_osv_findings(changes, queries, vulns_by_query)
    vulns_for = queries.zip(vulns_by_query).to_h { |query, vulns| [[query[:package][:name], query[:version]], vulns] }

    changes.filter_map do |change|
      old_vulns = vulns_for[[change[:name], change[:from].to_s]] || []
      new_vulns = vulns_for[[change[:name], change[:to].to_s]] || []

      if new_vulns.any?
        { name: change[:name], version: change[:to], ids: new_vulns, status: :affected }
      elsif old_vulns.any? && change[:kind] == :changed
        { name: change[:name], version: change[:to], ids: old_vulns, status: :fixed }
      end
    end
  end

  #
  # GitHub release notes for transitive majors, new and OSV-flagged packages
  #

  def interesting_changes(changes, advisories)
    flagged = advisories.to_set { |finding| finding[:name] }
    changes.reject { |change| change[:direct] }
      .select { |change| NOTEWORTHY_JUMPS.include?(change[:jump]) || flagged.include?(change[:name]) }
  end

  def fetch_release_notes(changes)
    changes.first(GITHUB_FETCH_MAX).filter_map do |change|
      repo = github_repo_for(change)
      next if !repo

      releases = releases_between(repo, change)

      # Keyed by name AND target version: the two pnpm lockfiles share many
      #   package names at different versions, which must not overwrite each other.
      [[change[:name], change[:to]], { repo: repo, releases: releases }] if releases.any?
    end.to_h
  end

  def github_repo_for(change)
    url =
      if change[:ecosystem] == 'RubyGems'
        meta = JSON.parse(Net::HTTP.get(URI("https://rubygems.org/api/v1/gems/#{change[:name]}.json")))
        meta['source_code_uri'] || meta['homepage_uri']
      else
        meta = JSON.parse(Net::HTTP.get(URI("https://registry.npmjs.org/#{change[:name].gsub('/', '%2F')}/latest")))
        meta.dig('repository', 'url')
      end
    url&.[](%r{github\.com[/:]([^/]+/[^/.]+)}, 1)
  rescue => e
    warn "Repository lookup for #{change[:name]} failed (#{e.class}: #{e.message})"
    nil
  end

  def releases_between(repo, change)
    uri     = URI("https://api.github.com/repos/#{repo}/releases?per_page=100")
    request = Net::HTTP::Get.new(uri)
    request['Authorization'] = "Bearer #{ENV['GITHUB_TOKEN']}" if !ENV['GITHUB_TOKEN'].to_s.empty?
    response = Net::HTTP.start(uri.hostname, uri.port, use_ssl: true) { |http| http.request(request) }
    if !response.is_a?(Net::HTTPSuccess)
      warn "GitHub releases for #{repo} unavailable (HTTP #{response.code})"
      return []
    end

    JSON.parse(response.body)
      .select { |release| release_in_range?(release, change) }
      .map    { |release| { tag: release['tag_name'], body: (release['body'] || '')[0, 1500] } }
  rescue => e
    warn "GitHub releases for #{repo} failed (#{e.class}: #{e.message})"
    []
  end

  def release_in_range?(release, change)
    version = release['tag_name'][%r{\d+\.\d+\.\d+(?:[-.][\w.]+)?\z}]
    return false if !version
    # Monorepos tag per package ("@scope/name@1.2.3") - require the package name.
    # Plain Ruby here, no ActiveSupport - so no String#exclude?.
    return false if release['tag_name'].include?('@') && !release['tag_name'].include?(change[:name]) # rubocop:disable Rails/NegateInclude

    from  = Gem::Version.new(change[:from].to_s.empty? ? '0' : change[:from])
    to    = Gem::Version.new(change[:to])
    value = Gem::Version.new(version)
    value > from && value <= to
  rescue ArgumentError
    false
  end

  #
  # Report: the structured input handed to the LLM (or dumped via --payload)
  #

  # Shortens the release notes until the report fits LLM_INPUT_MAX, so no section is lost; only a
  #   report that does not fit even without any release notes is cut.
  def build_report(mrs, changes, advisories, notes)
    report = nil
    NOTE_LIMITS.each do |note_limit|
      report = compose_report(mrs, changes, advisories, notes, note_limit)
      return report if report.length <= LLM_INPUT_MAX
    end
    report[0, LLM_INPUT_MAX]
  end

  def compose_report(mrs, changes, advisories, notes, note_limit)
    [
      "# Dependency changes for zammad/zammad, #{date_range}",
      report_security_section(changes, advisories),
      report_mr_section(mrs, note_limit),
      report_transitive_section(changes, advisories, notes, note_limit),
      report_remainder_section(changes),
    ].join("\n\n")
  end

  # Lines that mention breaking changes, security or deprecations come first, the rest of the note
  #   fills up what is left.
  def note_excerpt(text, limit)
    return text if text.length <= limit

    notable, other = text.lines.partition { |line| line.match?(NOTABLE_LINE) }
    (notable + other).join[0, limit].rstrip
  end

  def report_security_section(changes, advisories)
    lines = advisories.map do |finding|
      case finding[:status]
      when :affected then "- #{finding[:name]} #{finding[:version]} is AFFECTED by #{finding[:ids].join(', ')}"
      when :fixed    then "- #{finding[:name]}: the update to #{finding[:version]} fixes #{finding[:ids].join(', ')}"
      end
    end
    if @osv_failure
      return "## 1. Security advisories: CHECK INCOMPLETE\nThe OSV.dev lookup failed, so it is unknown whether any of the #{changes.size} changed/added packages is affected."
    end

    lines = ['No known advisories affect any changed or added package version.'] if lines.empty?

    "## 1. Security advisories (OSV.dev, all #{changes.size} changed/added packages checked)\n#{lines.join("\n")}"
  end

  def report_mr_section(mrs, note_limit)
    parts = mrs.map do |mr|
      packages = mr[:packages].map { |package| "#{package[:name]} #{package[:from]} -> #{package[:to]}" }.join(', ')
      notes    = note_limit.zero? ? [] : mr[:notes].map { |note| "Release notes (#{note[:source]}):\n#{note_excerpt(note[:text], note_limit)}" }
      ["### MR !#{mr[:iid]}: #{mr[:title]}", (packages.empty? ? nil : "Packages: #{packages}"), *notes].compact.join("\n")
    end

    "## 2. Direct updates (#{mrs.size} merged MRs, release notes mined by Renovate)\n\n#{parts.join("\n\n")}"
  end

  def report_transitive_section(changes, advisories, notes, note_limit)
    parts = interesting_changes(changes, advisories).map do |change|
      heading = change[:kind] == :added ? "#{change[:name]} #{change[:to]} (NEW, #{change[:ecosystem]})" : "#{change[:name]} #{change[:from]} -> #{change[:to]} (#{change[:jump]}, #{change[:ecosystem]})"
      body    =
        if (fetched = notes[[change[:name], change[:to]]])
          fetched[:releases].first(4).map { |release| "[#{release[:tag]}]\n#{note_excerpt(release[:body], note_limit)}" }.join("\n")
        else
          "(no release notes found - #{fallback_reference_link(change)})"
        end
      "### #{heading}\n#{body}"
    end
    return '## 3. Transitive major updates & new packages: none this week' if parts.empty?

    "## 3. Transitive major updates & new packages (release notes fetched from GitHub)\n\n#{parts.join("\n\n")}"
  end

  # A version diff link only makes sense for a package that had a previous
  #   version - an added package gets its registry page instead.
  def fallback_reference_link(change)
    if change[:kind] == :added
      if change[:ecosystem] == 'npm'
        "registry: https://www.npmjs.com/package/#{change[:name]}/v/#{change[:to]}"
      else
        "registry: https://rubygems.org/gems/#{change[:name]}/versions/#{change[:to]}"
      end
    else
      "diff: https://renovatebot.com/diffs/#{change[:ecosystem] == 'npm' ? 'npm' : 'rubygems'}/#{change[:name].gsub('/', '%2F')}/#{change[:from]}/#{change[:to]}"
    end
  end

  def report_remainder_section(changes)
    rest  = changes.reject { |change| change[:direct] || NOTEWORTHY_JUMPS.include?(change[:jump]) }
    lines = %i[minor patch].map do |jump|
      entries = rest.select { |change| change[:jump] == jump }
      "#{jump.capitalize}: #{entries.map { |change| "#{change[:name]} #{change[:from]}->#{change[:to]}" }.join(', ')}"
    end

    "## 4. Remaining transitive changes (version bumps only)\n#{lines.join("\n")}"
  end

  #
  # Digest: LLM with mechanical fallback
  #

  def llm_digest(report)
    return nil if @no_llm
    raise 'LLM_API_URL is not set' if LLM_API_URL.empty?
    raise 'no token (LLM_API_KEY or ZAMMAD_AI_TOKEN) is set' if LLM_API_KEY.empty?

    model    = llm_model
    uri      = llm_uri('chat/completions')
    response = Net::HTTP.start(uri.hostname, uri.port, use_ssl: uri.scheme == 'https', open_timeout: 30, read_timeout: LLM_TIMEOUT) do |http|
      http.request(llm_request(uri, model, report))
    end
    raise "HTTP #{response.code}: #{response.body[0, 200]}" if !response.is_a?(Net::HTTPSuccess)

    llm_response_text(response.body)
  rescue => e
    @llm_failure = e.message[0, 300]
    warn "LLM digest failed (#{@llm_failure}), falling back to the mechanical digest"
    nil
  end

  def llm_response_text(body)
    result = JSON.parse(body)
    raise "unexpected JSON payload (#{result.class})" if !result.is_a?(Hash)

    error = result['error']
    raise "API error: #{error.is_a?(Hash) ? error['message'] || error['code'] : error}" if error

    report_llm_usage(result)
    choice = Array(result['choices']).first
    raise 'malformed response (no choice)' if !choice.is_a?(Hash)
    # Anything but a regular end ("length", "content_filter", ...) leaves the answer cut off or withheld.
    raise "incomplete response (finish reason: #{choice['finish_reason'].inspect})" if choice['finish_reason'] != 'stop'

    text = choice.dig('message', 'content')
    raise 'empty response' if !text.is_a?(String) || text.strip.empty?

    text.strip
  end

  # Models come and go, so no model is fixed: newer models are assumed to summarize better. The job log
  #   names the offered models when none fits.
  def llm_model
    offered = llm_offered_models
    model   =
      if LLM_MODELS.any?
        LLM_MODELS.find { |candidate| offered.key?(candidate) }
      else
        offered.reject { |id, _created| id.match?(EMBEDDING_MODEL) }.max_by { |_id, created| created }&.first
      end
    model || raise("no suitable model offered (wanted: #{LLM_MODELS.any? ? LLM_MODELS.join(', ') : 'newest'}, available: #{offered.keys.join(', ')})")
  end

  # Model id => creation time
  def llm_offered_models
    uri      = llm_uri('models')
    response = Net::HTTP.start(uri.hostname, uri.port, use_ssl: uri.scheme == 'https', open_timeout: 30, read_timeout: 60) do |http|
      http.get(uri.request_uri, 'Authorization' => "Bearer #{LLM_API_KEY}")
    end
    raise "model list HTTP #{response.code}" if !response.is_a?(Net::HTTPSuccess)

    Array(JSON.parse(response.body)['data'])
      .select { |entry| entry.is_a?(Hash) && entry['id'].is_a?(String) }
      .to_h { |entry| [entry['id'], entry['created'].to_i] }
  end

  # The API key must not travel in clear text; plain HTTP is fine only for a local service.
  def llm_uri(endpoint)
    uri = URI("#{LLM_API_URL.chomp('/')}#{LLM_OPENAI_PATH}/#{endpoint}")
    raise "LLM_API_URL must use https (got #{uri.scheme}://#{uri.host})" if uri.scheme != 'https' && %w[localhost 127.0.0.1 ::1].none?(uri.hostname)

    uri
  end

  def llm_request(uri, model, report)
    request      = Net::HTTP::Post.new(uri, 'Content-Type' => 'application/json', 'Authorization' => "Bearer #{LLM_API_KEY}")
    request.body = {
      model:       model,
      messages:    [
        { role: 'system', content: SYSTEM_PROMPT },
        { role: 'user', content: "Here is this week's report:\n\n#{report}" },
      ],
      temperature: 0.1,
    }.to_json
    request
  end

  # Goes to stderr so the digest itself stays clean on stdout (--dry-run).
  def report_llm_usage(result)
    usage = result['usage'].is_a?(Hash) ? result['usage'] : {}
    warn format('LLM usage (%s): %d prompt tokens, %d generated tokens',
                result['model'], usage['prompt_tokens'].to_i, usage['completion_tokens'].to_i)
  end

  # Kept as short as the AI digest: security, one line per release note that mentions breaking
  #   changes, security or deprecations, and the rest as counts.
  def fallback_digest(mrs, changes, advisories)
    [
      "#### :package: Dependency digest #{date_range}",
      fallback_security(changes, advisories),
      keyword_highlights(mrs),
      fallback_routine(mrs, changes),
    ].compact.join("\n\n")
  end

  def fallback_security(changes, advisories)
    affected = advisories.select { |finding| finding[:status] == :affected }
    fixed    = advisories.select { |finding| finding[:status] == :fixed }

    lines = affected.map { |finding| "- :rotating_light: **#{finding[:name]}** #{finding[:version]} is affected by #{finding[:ids].join(', ')}" }
    lines += fixed.map { |finding| "- :white_check_mark: **#{finding[:name]}**: update to #{finding[:version]} fixes #{finding[:ids].join(', ')}" }
    if @osv_failure
      lines = [":warning: Advisory check incomplete - OSV.dev could not be queried for the #{changes.size} changed packages."]
    elsif lines.empty?
      lines = ["No known advisories affect any changed package (#{changes.size} checked via OSV.dev)."]
    end

    "**:rotating_light: Security**\n#{lines.join("\n")}"
  end

  def keyword_highlights(mrs)
    hits = mrs.filter_map do |mr|
      line = mr[:notes].lazy.filter_map { |note| notable_line(note[:text]) }.first
      next if !line

      "- [!#{mr[:iid]}](#{mr[:url]}) **#{mr_subject(mr)}**: #{line}"
    end
    return nil if hits.empty?

    more = hits.size > FALLBACK_HIGHLIGHTS_MAX ? "\n_and #{hits.size - FALLBACK_HIGHLIGHTS_MAX} more_" : ''
    "**:warning: From the release notes** _(keyword-based)_\n#{hits.first(FALLBACK_HIGHLIGHTS_MAX).join("\n")}#{more}"
  end

  # The first line that mentions breaking changes, security or deprecations, as plain text. For a
  #   bare heading like "Breaking Changes" the line below it says what changed.
  def notable_line(text)
    lines = text.lines.map { |line| plain_text(line) }.reject(&:empty?)
    index = lines.index { |line| line.match?(NOTABLE_LINE) }
    return nil if !index

    line = lines[index]
    line = "#{line}: #{lines[index + 1]}" if line.length < 30 && lines[index + 1]
    line.length > FALLBACK_LINE_MAX ? "#{line[0, FALLBACK_LINE_MAX].sub(%r{\s+\S*\z}, '')} …" : line
  end

  # Without links, emphasis and code marks, so a shortened line cannot leave markup open.
  def plain_text(line)
    line
      .gsub(%r{\[([^\]]*)\]\([^)]*\)}, '\\1')
      .delete('`*\\')
      .sub(%r{\A[\s\-#>]+}, '')
      .gsub(%r{\p{So}}, '')
      .gsub(%r{[[:space:]]+}, ' ')
      .strip
  end

  def mr_subject(merge_request)
    return merge_request[:title] if merge_request[:packages].empty?

    merge_request[:packages].map { |package| "#{package[:name]} `#{package[:from]}` → `#{package[:to]}`" }.first(2).join(', ')
  end

  def fallback_routine(mrs, changes)
    transitive = changes.count { |change| !change[:direct] }
    "**Routine** #{mrs.size} dependency MRs merged, #{transitive} transitive lockfile changes."
  end

  #
  # Webhook and GitLab API
  #

  def post_to_webhook(message, status:)
    webhook = ENV.fetch('DEPENDENCY_DIGEST_WEBHOOK_URL') { abort 'DEPENDENCY_DIGEST_WEBHOOK_URL is not set (use --dry-run for local testing)' }

    payload = {
      username:    'Dependency Digest',
      attachments: [{ color: ATTACHMENT_COLORS.fetch(status), text: message }],
    }
    response = Net::HTTP.post(URI(webhook), payload.to_json, 'Content-Type' => 'application/json')
    abort "Webhook delivery failed: #{response.code} #{response.body}" if !response.is_a?(Net::HTTPSuccess)

    puts 'Digest posted.'
  end

  # Outside CI (no CI_* variables), API URL and project are derived from the origin
  # remote, so the script works in any clone without configuration.
  def gitlab_api_url
    @gitlab_api_url ||= GITLAB_API_URL || "https://#{git_remote[:host]}/api/v4"
  end

  def gitlab_project
    @gitlab_project ||= GITLAB_PROJECT_ID || URI.encode_www_form_component(git_remote[:path])
  end

  def git_remote
    @git_remote ||= begin
      url = `git remote get-url origin`.strip
      {
        host: url[%r{@([^:/]+)[:/]}, 1] || URI(url).host,
        path: url[%r{[:/]([\w.-]+/[\w.-]+?)(?:\.git)?\z}, 1],
      }
    end
  end

  def gitlab_get(path, params)
    uri = URI("#{gitlab_api_url}/projects/#{gitlab_project}/#{path}")
    uri.query = URI.encode_www_form(params)

    request = Net::HTTP::Get.new(uri)
    request['PRIVATE-TOKEN'] = GITLAB_TOKEN if GITLAB_TOKEN

    response = Net::HTTP.start(uri.hostname, uri.port, use_ssl: uri.scheme == 'https') { |http| http.request(request) }
    abort "GitLab API request failed: #{response.code} #{response.body[0, 200]}" if !response.is_a?(Net::HTTPSuccess)

    JSON.parse(response.body)
  end
end

if $PROGRAM_NAME == __FILE__
  options = { since_days: 7 }
  OptionParser.new do |parser|
    parser.on('--since DAYS', Integer, 'Look back this many days (default: 7)') { |days| options[:since_days] = days }
    parser.on('--dry-run', 'Print the digest instead of posting it')            { options[:dry_run] = true }
    parser.on('--payload', 'Print the report that would be handed to the LLM')  { options[:payload_only] = true }
    parser.on('--no-llm', 'Skip the LLM and compose the mechanical digest') { options[:no_llm] = true }
  end.parse!

  DependencyDigest.new(**options).run
end
