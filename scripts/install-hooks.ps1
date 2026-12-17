<#
.SYNOPSIS
    Configures git to use `.githooks/` and runs an initial secret scan.
#>

$ErrorActionPreference = "Stop"

$repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
Push-Location $repoRoot

try {
    if (-not (Test-Path (Join-Path $repoRoot ".git"))) {
        throw "Not a git repository. Run 'git init' first."
    }

    git config core.hooksPath .githooks
    if ($LASTEXITCODE -ne 0) {
        throw "Failed to set core.hooksPath."
    }

    # Ensure pre-commit hook has executable bit in git index if already tracked
    $tracked = git ls-files .githooks/pre-commit
    if (-not [string]::IsNullOrWhiteSpace($tracked)) {
        git update-index --chmod=+x .githooks/pre-commit
    }

    Write-Output "[install-hooks] Configured git core.hooksPath = .githooks"

    & (Join-Path $PSScriptRoot "secret-scan.ps1")
}
finally {
    Pop-Location
}
