##
## Authenticate via command below in order to run this script:
## gh auth login -h github.com -p https -w -s "repo,admin:org,workflow"
##

param(
    [string]$Org = "mwakamatsu-organization",
    [string]$Team = "org-ai103",
    [ValidateSet("public", "private", "internal")]
    [string]$Visibility = "public"
)

$ErrorActionPreference = "Stop"

$Repositories = @(
    @{
        Name        = ".github"
        Description = "Organization profile and AI-103 certification study dashboard"
        Topics      = @("ai-103", "azure-ai", "study-guide")
    },
    @{
        Name        = "00-ai-103-study-hub"
        Description = "Shared infrastructure (Bicep/Terraform), automation scripts, and general AI-103 study notes"
        Topics      = @("ai-103", "azure-ai", "bicep", "iac")
    },
    @{
        Name        = "01-plan-and-manage"
        Description = "AI-103 (25-30%): Plan and manage an Azure AI solution - Foundry, security, RBAC, and CI/CD"
        Topics      = @("ai-103", "microsoft-foundry", "azure-ai", "mlops")
    },
    @{
        Name        = "02-genai-and-agents"
        Description = "AI-103 (30-35%): Implement generative AI and agentic solutions - Agents, RAG, and Foundry SDK"
        Topics      = @("ai-103", "azure-ai-agents", "rag", "generative-ai")
    },
    @{
        Name        = "03-computer-vision"
        Description = "AI-103 (10-15%): Implement computer vision solutions - Azure AI Vision and multimodal analysis"
        Topics      = @("ai-103", "computer-vision", "azure-ai-vision")
    },
    @{
        Name        = "04-text-analysis"
        Description = "AI-103 (10-15%): Implement text analysis solutions - Azure AI Language, Speech, and translation"
        Topics      = @("ai-103", "nlp", "azure-ai-language", "azure-speech")
    },
    @{
        Name        = "05-info-extraction"
        Description = "AI-103 (10-15%): Implement information extraction solutions - Document Intelligence and Content Understanding"
        Topics      = @("ai-103", "document-intelligence", "ocr", "information-extraction")
    }
)

# =========================
# 1. TEAM PROVISIONING (IDEMPOTENT)
# =========================
Write-Host "Checking team '$Team' in organization '$Org'..." -ForegroundColor Cyan

$TeamId = $null
try {
    $TeamId = gh api "orgs/$Org/teams/$Team" --jq '.id' 2>$null
}
catch {
    $TeamId = $null
}

if (-not $TeamId) {
    Write-Host "Creating team '$Team'..." -ForegroundColor Yellow
    $TeamPayload = @{
        name        = $Team
        description = "Builders and reviewers for AI-103 certification scenarios"
        privacy     = "closed"
    } | ConvertTo-Json -Compress

    $TeamId = $TeamPayload | gh api -X POST "orgs/$Org/teams" `
        -H "Accept: application/vnd.github+json" `
        --input - `
        --jq '.id'

    Write-Host "Team '$Team' created with ID: $TeamId" -ForegroundColor Green
}
else {
    Write-Host "Team '$Team' already exists (ID: $TeamId)." -ForegroundColor DarkGray
}

# Ensure current authenticated user is added as a team maintainer
$CurrentUser = gh api user --jq '.login'
Write-Host "Ensuring '$CurrentUser' is a maintainer of '$Team'..."
gh api -X PUT "orgs/$Org/teams/$Team/memberships/$CurrentUser" `
    -f role="maintainer" `
    -H "Accept: application/vnd.github+json" | Out-Null

# =========================
# 2. REPOSITORY PROVISIONING (IDEMPOTENT)
# =========================
Write-Host "`nStarting repository creation for organization: $Org" -ForegroundColor Cyan

foreach ($Item in $Repositories) {
    $RepoName = $Item.Name
    $FullRepoName = "$Org/$RepoName"

    Write-Host "`nChecking repository: $FullRepoName..." -ForegroundColor Yellow

    # Check if repository already exists (idempotent)
    $RepoExists = $false
    $PreviousPreference = $ErrorActionPreference
    $ErrorActionPreference = "Continue"

    gh repo view $FullRepoName *> $null
    if ($LASTEXITCODE -eq 0) {
        $RepoExists = $true
    }

    $ErrorActionPreference = $PreviousPreference

    if (-not $RepoExists) {
        Write-Host "Creating repository: $FullRepoName..." -ForegroundColor Green
        gh repo create $FullRepoName `
            --$Visibility `
            --description $Item.Description `
            --add-readme

        # Short delay to ensure default branch propagation
        Start-Sleep -Seconds 2
    }
    else {
        Write-Host "Repository already exists. Updating description..." -ForegroundColor DarkGray
        gh repo edit $FullRepoName --description $Item.Description
    }

    # Apply repository topics via GitHub API
    Write-Host "Applying topics to $FullRepoName..."
    $TopicsPayload = @{ names = $Item.Topics } | ConvertTo-Json -Compress
    $TopicsPayload | gh api -X PUT "repos/$FullRepoName/topics" `
        -H "Accept: application/vnd.github+json" `
        --input - | Out-Null
}

Write-Host "`nTeam and repository creation process completed!" -ForegroundColor Cyan
