#!/usr/bin/env ruby
# Copyright (C) 2012-2026 Zammad Foundation, https://zammad-foundation.org/

# Puts the GitHub issues of merged MRs with the GitLab label "UAT" on a GitHub project
#   board, with the Status "Ready for UAT", to hand finished work over to user acceptance
#   testing. Which board is configured in the environment.
#
# An MR's issue is the first GitHub issue URL of the board's organization in the MR
#   description (the template's "Issue Link"). An MR without one is skipped with a warning.
#
# Runs after every merge into develop (see .gitlab/ci/automate.yml). Every run looks at
#   the MRs merged within the last UAT_BOARD_SINCE_DAYS days, so a failed run is caught up
#   by the next merge; the default of 5 also covers a weekend without merges. That makes
#   reruns the normal case: an issue already on the board moves only from no Status or
#   from "Todo", the Status the board's "Item added to project" workflow sets; any other
#   Status stays untouched.
#
# Usage:
#   ruby .gitlab/uat_board.rb [--dry-run]
#
# Environment:
#   UAT_BOARD_GITHUB_TOKEN      GitHub token with the organization permission "Projects: Read and write"
#                               and "Issues: Read-only" on every repository an MR links to (required)
#   UAT_BOARD_ORG               GitHub organization that owns the board (required)
#   UAT_BOARD_PROJECT_NUMBER    number of the board within that organization (required)
#   UAT_BOARD_TARGET_BRANCH     only MRs merged into this branch (default: CI_DEFAULT_BRANCH)
#   UAT_BOARD_SINCE_DAYS        look back this many days (default: 5)
#   CI_API_V4_URL               GitLab API base URL (default: derived from the origin remote)
#   CI_PROJECT_ID               GitLab project id or URL-encoded path (default: derived from the origin remote)
#   GITLAB_API_TOKEN            GitLab token with read_api scope (falls back to RENOVATE_TOKEN)

require 'json'
require 'net/http'
require 'optparse'
require 'time'
require 'uri'

class UatBoard
  GITLAB_API_URL    = ENV.fetch('CI_API_V4_URL', nil) # derived from the origin remote if unset
  GITLAB_PROJECT_ID = ENV.fetch('CI_PROJECT_ID', nil) # dito, as URL-encoded project path
  GITLAB_TOKEN      = (ENV['GITLAB_API_TOKEN'] || ENV.fetch('RENOVATE_TOKEN', nil))&.strip
  GITHUB_GRAPHQL    = URI('https://api.github.com/graphql')
  REQUIRED_ENV      = %w[UAT_BOARD_GITHUB_TOKEN UAT_BOARD_ORG UAT_BOARD_PROJECT_NUMBER].freeze
  LABEL             = 'UAT'.freeze
  STATUS            = 'Ready for UAT'.freeze
  MOVABLE_STATUSES  = [nil, 'Todo'].freeze # nil: on the board without a Status

  def initialize(env: ENV, dry_run: false)
    @env     = env
    @dry_run = dry_run

    missing = REQUIRED_ENV.select { |name| setting(name).nil? }
    abort "Missing environment variables: #{missing.join(', ')}" if missing.any?

    @github_token     = setting('UAT_BOARD_GITHUB_TOKEN')
    @org              = setting('UAT_BOARD_ORG')
    @project_number   = integer_setting('UAT_BOARD_PROJECT_NUMBER')
    @target_branch    = setting('UAT_BOARD_TARGET_BRANCH') || setting('CI_DEFAULT_BRANCH') || abort('UAT_BOARD_TARGET_BRANCH is not set.')
    @since_days       = integer_setting('UAT_BOARD_SINCE_DAYS', default: 5)
    @issue_url        = %r{https://github\.com/(#{Regexp.escape(@org)})/([\w.-]+)/issues/(\d+)}
  end

  def run
    failures = 0
    issues_of(merged_merge_requests).each do |issue, merge_request|
      puts "!#{merge_request['iid']} #{issue.join('/')}: #{place(*issue)}"
    rescue => e
      failures += 1
      warn "!#{merge_request['iid']} #{issue.join('/')}: #{e.message}"
    end

    exit 1 if failures.positive?
  end

  # Maps every linked issue to the newest MR that names it (GitLab lists the newest first),
  #   so an issue with several merged MRs is handled once.
  def issues_of(merge_requests)
    merge_requests.each_with_object({}) do |merge_request, issues|
      issue = issue_of(merge_request)
      if issue
        issues[issue] ||= merge_request
      else
        warn "!#{merge_request['iid']}: carries the #{LABEL} label, but names no GitHub issue - skipped."
      end
    end
  end

  def issue_of(merge_request)
    match = merge_request['description'].to_s.match(@issue_url)
    match && [match[1], match[2], Integer(match[3], 10)]
  end

  private

  def setting(name)
    value = @env[name].to_s.strip
    value.empty? ? nil : value
  end

  def integer_setting(name, default: nil)
    value = setting(name)
    return default if value.nil?

    Integer(value, 10, exception: false) || abort("#{name} is not a number: #{value}")
  end

  def merged_merge_requests
    params = {
      state:         'merged',
      target_branch: @target_branch,
      labels:        LABEL,
      merged_after:  (Time.now.utc - (@since_days * 86_400)).iso8601,
      per_page:      100,
    }

    (1..).each_with_object([]) do |page, merge_requests|
      batch = gitlab_get('merge_requests', params.merge(page: page))
      merge_requests.concat(batch)
      break merge_requests if batch.size < params[:per_page]
    end
  end

  # Returns what happened, as the rest of the log line.
  def place(owner, repo, number)
    issue = github_issue(owner, repo, number)
    item  = issue.dig('projectItems', 'nodes').find { |node| node.dig('project', 'id') == board[:project_id] }

    if item
      status = item.dig('status', 'name')
      return "already on the board, Status '#{status}'" if !movable?(status)
      return "would move from Status '#{status || 'none'}' to '#{STATUS}'" if @dry_run

      update_status(item['id'])
      return "moved from Status '#{status || 'none'}' to '#{STATUS}'"
    end

    return "would be added with Status '#{STATUS}'" if @dry_run

    item   = add_item(issue['id'])
    status = item.dig('status', 'name')
    # Another run can add the issue between the read and the add. GitHub then returns the
    #   existing item, so its Status is checked rather than assumed to be empty.
    return "already on the board, Status '#{status}'" if !movable?(status)

    update_status(item['id'])
    "added with Status '#{STATUS}'"
  end

  def movable?(status)
    MOVABLE_STATUSES.include?(status)
  end

  def board
    @board ||= begin
      project = github_graphql(<<~GRAPHQL, org: @org, number: @project_number).dig('organization', 'projectV2')
        query($org: String!, $number: Int!) {
          organization(login: $org) {
            projectV2(number: $number) {
              id
              status: field(name: "Status") {
                ... on ProjectV2SingleSelectField { id options { id name } }
              }
            }
          }
        }
      GRAPHQL
      raise "The board (#{@org} project #{@project_number}) is not accessible." if !project

      option = project.dig('status', 'options')&.find { |o| o['name'] == STATUS }
      raise "The board has no Status '#{STATUS}'." if !option

      { project_id: project['id'], field_id: project.dig('status', 'id'), option_id: option['id'] }
    end
  end

  def github_issue(owner, repo, number)
    issue = github_graphql(<<~GRAPHQL, owner: owner, repo: repo, number: number).dig('repository', 'issue')
      query($owner: String!, $repo: String!, $number: Int!) {
        repository(owner: $owner, name: $repo) {
          issue(number: $number) {
            id
            projectItems(first: 50) {
              nodes {
                id
                project { id }
                status: fieldValueByName(name: "Status") {
                  ... on ProjectV2ItemFieldSingleSelectValue { name }
                }
              }
            }
          }
        }
      }
    GRAPHQL
    raise 'the issue does not exist or is not accessible with the token.' if !issue

    issue
  end

  def add_item(content_id)
    github_graphql(<<~GRAPHQL, projectId: board[:project_id], contentId: content_id).dig('addProjectV2ItemById', 'item')
      mutation($projectId: ID!, $contentId: ID!) {
        addProjectV2ItemById(input: {projectId: $projectId, contentId: $contentId}) {
          item {
            id
            status: fieldValueByName(name: "Status") {
              ... on ProjectV2ItemFieldSingleSelectValue { name }
            }
          }
        }
      }
    GRAPHQL
  end

  def update_status(item_id)
    github_graphql(<<~GRAPHQL, projectId: board[:project_id], itemId: item_id, fieldId: board[:field_id], optionId: board[:option_id])
      mutation($projectId: ID!, $itemId: ID!, $fieldId: ID!, $optionId: String!) {
        updateProjectV2ItemFieldValue(input: {
          projectId: $projectId, itemId: $itemId, fieldId: $fieldId,
          value: {singleSelectOptionId: $optionId}
        }) { projectV2Item { id } }
      }
    GRAPHQL
  end

  def github_graphql(query, **variables)
    request = Net::HTTP::Post.new(GITHUB_GRAPHQL, 'Content-Type' => 'application/json')
    request['Authorization'] = "Bearer #{@github_token}"
    request.body = { query: query, variables: variables }.to_json

    response = Net::HTTP.start(GITHUB_GRAPHQL.hostname, GITHUB_GRAPHQL.port, use_ssl: true) { |http| http.request(request) }
    raise "GitHub API request failed: #{response.code} #{response.body[0, 200]}" if !response.is_a?(Net::HTTPSuccess)

    body = JSON.parse(response.body)
    raise "GitHub API error: #{body['errors'].first['message']}" if body['errors']

    body['data']
  end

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
  options = {}
  OptionParser.new do |parser|
    parser.on('--dry-run', 'Print what would change on the board, change nothing') { options[:dry_run] = true }
  end.parse!

  UatBoard.new(**options).run
end
