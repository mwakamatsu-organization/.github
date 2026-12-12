##
## Authenticate via command below in order to run this script:
## gh auth login -h github.com -p https -w -s "repo,admin:org,workflow"
##
## Run for multiple repositories in a powershell terminal with:
## $Repositories = @(
##     ".github",
##     "00-ai-103-study-hub",
##     "01-plan-and-manage",
##     "02-genai-and-agents",
##     "03-computer-vision",
##     "04-text-analysis",
##     "05-info-extraction"
## )
## 
## foreach ($Repo in $Repositories) {
##     .\configure-repo.ps1 -Repo $Repo
## }

param(
    # Default organization (can be overridden)
    [string]$Org = "mwakamatsu-organization",

    [Parameter(Mandatory = $true)]
    [string]$Repo,

    # Team slug (e.g., org-ai103 from mwakamatsu-organization/org-ai103)
    [string]$Team = "org-ai103"
)

$ErrorActionPreference = "Stop"

$repoFull = "$Org/$Repo"

Write-Host "Configuring repository..." -ForegroundColor Cyan
Write-Host "Organization: $Org"
Write-Host "Repository:   $Repo"
Write-Host "Team:         $Team"

# =========================
# 1. RULESET - protect main (IDEMPOTENT)
# =========================

Write-Host "Ensuring ruleset is idempotent (cleanup existing)..."

$existingRulesetIds = gh api "repos/$repoFull/rulesets" `
    --jq '.[] | select(.name=="protect-main") | .id'

foreach ($id in $existingRulesetIds) {
    Write-Host "Deleting existing ruleset id: $id" -ForegroundColor Yellow
    gh api -X DELETE "repos/$repoFull/rulesets/$id" | Out-Null
}

$rulesetJson = @"
{
  "name": "protect-main",
  "target": "branch",
  "enforcement": "active",
  "conditions": {
    "ref_name": {
      "include": [
        "refs/heads/main",
        "refs/heads/master"
      ],
      "exclude": []
    }
  },
  "rules": [
    { "type": "deletion" },
    { "type": "non_fast_forward" },
    {
      "type": "pull_request",
      "parameters": {
        "required_approving_review_count": 0,
        "dismiss_stale_reviews_on_push": true,
        "require_code_owner_review": false,
        "require_last_push_approval": false,
        "required_review_thread_resolution": true,
        "required_reviewers": [],
        "allowed_merge_methods": ["squash"]
      }
    }
  ]
}
"@

Write-Host "Applying ruleset..."
$rulesetJson | gh api -X POST "repos/$repoFull/rulesets" `
    -H "Accept: application/vnd.github+json" `
    --input - | Out-Null

# =========================
# 2. REPOSITORY SETTINGS
# =========================

$repoSettingsJson = @"
{
  "allow_squash_merge": true,
  "allow_merge_commit": false,
  "allow_rebase_merge": false,
  "delete_branch_on_merge": true,
  "has_wiki": false,
  "has_projects": false
}
"@

Write-Host "Applying repository settings..."
$repoSettingsJson | gh api -X PATCH "repos/$repoFull" `
    -H "Accept: application/vnd.github+json" `
    --input - | Out-Null

# =========================
# 3. ENVIRONMENTS
# =========================

Write-Host "Creating environments..."

# Development
gh api -X PUT "repos/$repoFull/environments/development" | Out-Null

# Prerelease
gh api -X PUT "repos/$repoFull/environments/prerelease" | Out-Null

# Resolve team ID
Write-Host "Resolving team id for $Org/$Team..."
$teamId = gh api "orgs/$Org/teams/$Team" --jq '.id'

if (-not $teamId) {
    throw "Could not resolve team id for '$Org/$Team'"
}

# Production with full governance
Write-Host "Creating/updating production environment..."
gh api -X PUT "repos/$repoFull/environments/production" `
    --field "reviewers[][type]=Team" `
    --field "reviewers[][id]=$teamId" `
    --field "prevent_self_review=false" `
    --field "deployment_branch_policy[protected_branches]=true" `
    --field "deployment_branch_policy[custom_branch_policies]=false" | Out-Null

# =========================
# 4. TEAM PERMISSIONS
# =========================

Write-Host "Assigning team admin permissions..."
gh api -X PUT "orgs/$Org/teams/$Team/repos/$Org/$Repo" `
    -f permission=admin `
    -H "Accept: application/vnd.github+json" | Out-Null

Write-Host "Repository '$repoFull' configured successfully (idempotent)." -ForegroundColor Green
