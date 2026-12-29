<#
.SYNOPSIS
    Scans repository files for accidental secrets, live webhooks, private IPs, MACs, and personal paths.

.DESCRIPTION
    Checks either git staged files (-StagedOnly, used by .githooks/pre-commit) or all working-tree
    files outside .git/. Also loads optional user-defined regex/literal patterns from a gitignored
    `.secret-scan.local.txt` file in the repository root.

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File .\scripts\secret-scan.ps1

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File .\scripts\secret-scan.ps1 -StagedOnly
#>

[CmdletBinding()]
param(
    [switch]$StagedOnly
)

$ErrorActionPreference = "Stop"

$repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
Push-Location $repoRoot

try {
    $targetFiles = @()

    if ($StagedOnly) {
        $staged = git diff --cached --name-only --diff-filter=ACM 2>$null
        if ($LASTEXITCODE -ne 0) {
            throw "Failed to query git staged files."
        }
        foreach ($rel in $staged) {
            if (-not [string]::IsNullOrWhiteSpace($rel)) {
                $full = Join-Path $repoRoot $rel
                if (Test-Path -LiteralPath $full -PathType Leaf) {
                    $targetFiles += $rel.Replace("\", "/")
                }
            }
        }
    } else {
        $allFiles = Get-ChildItem -Path $repoRoot -Recurse -File -Force | Where-Object {
            $_.FullName -notmatch '([\\/]\.git([\\/]|$))'
        }
        foreach ($f in $allFiles) {
            $rel = $f.FullName.Substring($repoRoot.Length).TrimStart("\", "/").Replace("\", "/")
            if ($rel -ne ".secret-scan.local.txt") {
                $targetFiles += $rel
            }
        }
    }

    if ($targetFiles.Count -eq 0) {
        Write-Output "[secret-scan] No files to scan."
        exit 0
    }

    # Build sensitive header pattern dynamically so this script does not self-trigger.
    $privateKeyRegex = "-----BEGIN " + "[A-Z0-9 ]*PRIVATE KEY-----"

    $allowedIpPrefixes = @(
        "192.168.10.",
        "192.168.20.",
        "192.168.30.",
        "172.18.0."
    )

    $allowedMacs = @(
        "00:00:00:00:00:00",
        "ff:ff:ff:ff:ff:ff",
        "aa:bb:cc:dd:ee:ff"
    )

    $allowedEmails = @(
        "example.com",
        "example.org",
        "example.net",
        "home.example.com"
    )

    $allowedUsers = @(
        "homelab",
        "user",
        "ubuntu",
        "admin",
        "your_user",
        "username",
        "example"
    )

    $localPatterns = @()
    $localFile = Join-Path $repoRoot ".secret-scan.local.txt"
    if (Test-Path -LiteralPath $localFile) {
        foreach ($rawLine in Get-Content -LiteralPath $localFile -Encoding UTF8) {
            $trimmed = $rawLine.Trim()
            if (-not [string]::IsNullOrWhiteSpace($trimmed) -and -not $trimmed.StartsWith("#")) {
                $localPatterns += $trimmed
            }
        }
    }

    $findings = New-Object System.Collections.Generic.List[object]

    foreach ($relPath in $targetFiles) {
        $fullPath = Join-Path $repoRoot $relPath
        $ext = [System.IO.Path]::GetExtension($fullPath).ToLowerInvariant()
        if ($ext -in @(".png", ".jpg", ".jpeg", ".gif", ".ico", ".woff", ".woff2", ".exe", ".dll", ".zip", ".gz", ".tar")) {
            continue
        }

        $lines = Get-Content -LiteralPath $fullPath -Encoding UTF8 -ErrorAction SilentlyContinue
        if ($null -eq $lines) { continue }

        $lineNum = 0
        foreach ($line in $lines) {
            $lineNum++

            # 1. Live Discord webhook URL
            if ($line -match 'https://(?:ptb\.|canary\.)?discord(?:app)?\.com/api/webhooks/[0-9]{10,}/[A-Za-z0-9_-]{20,}') {
                $findings.Add([pscustomobject]@{ File = $relPath; Line = $lineNum; Rule = "Live Discord Webhook URL" })
            }

            # 2. Numeric Discord snowflake mention
            if ($line -match '<@(?:!|&)?[0-9]{17,20}>') {
                $findings.Add([pscustomobject]@{ File = $relPath; Line = $lineNum; Rule = "Numeric Discord Snowflake Mention" })
            }

            # 3. Discord bot token shape
            if ($line -match '\b[MN][A-Za-z0-9_-]{23,28}\.[A-Za-z0-9_-]{6}\.[A-Za-z0-9_-]{27,}\b') {
                $findings.Add([pscustomobject]@{ File = $relPath; Line = $lineNum; Rule = "Discord Bot Token" })
            }

            # 4. Private key block
            if ($line -match $privateKeyRegex) {
                $findings.Add([pscustomobject]@{ File = $relPath; Line = $lineNum; Rule = "Private Key Material" })
            }

            # 5. Known API/PAT token prefixes
            if ($line -match '\b(ghp_[A-Za-z0-9]{20,}|github_pat_[A-Za-z0-9_]{20,}|AIza[0-9A-Za-z_-]{20,}|xoxb-[0-9A-Za-z-]{20,}|sk-[A-Za-z0-9]{20,})\b') {
                $findings.Add([pscustomobject]@{ File = $relPath; Line = $lineNum; Rule = "Known API Token Prefix" })
            }

            # 6. Hardcoded non-placeholder secret values on config keys
            if ($line -match '(?i)(?:^|[\s"''`])(?:[A-Z0-9_]*(?:PASSWORD|TOKEN|API_KEY|SECRET|WEBHOOK)[A-Z0-9_]*)\s*[:=]\s*["'']?([^\s"''#`,}]+)') {
                $val = $Matches[1]
                $isSafe = (
                    $val.StartsWith('${') -or
                    $val.StartsWith('!secret') -or
                    $val.StartsWith('CHANGE_ME') -or
                    $val.StartsWith('YOUR_') -or
                    $val.StartsWith('<') -or
                    $val.StartsWith('os.') -or
                    $val.StartsWith('process.') -or
                    $val.StartsWith('$') -or
                    $val -in @('""', "''", 'true', 'false', 'null', 'INFO', 'none') -or
                    ($val -match 'YOUR_WEBHOOK_ID|YOUR_WEBHOOK_TOKEN|YOUR_ID|YOUR_TOKEN')
                )
                if (-not $isSafe) {
                    $findings.Add([pscustomobject]@{ File = $relPath; Line = $lineNum; Rule = "Hardcoded Secret Assignment" })
                }
            }

            # 7. Private RFC 1918 IPv4 outside allowed documentation subnets
            $ipMatches = [regex]::Matches($line, '\b(?:10\.\d{1,3}\.\d{1,3}\.\d{1,3}|172\.(?:1[6-9]|2\d|3[01])\.\d{1,3}\.\d{1,3}|192\.168\.\d{1,3}\.\d{1,3})\b')
            foreach ($m in $ipMatches) {
                $ip = $m.Value
                $allowed = $false
                foreach ($prefix in $allowedIpPrefixes) {
                    if ($ip.StartsWith($prefix)) { $allowed = $true; break }
                }
                if (-not $allowed) {
                    $findings.Add([pscustomobject]@{ File = $relPath; Line = $lineNum; Rule = "Non-Example Private IP ($ip)" })
                }
            }

            # 8. Non-placeholder MAC address
            $macMatches = [regex]::Matches($line, '\b(?:[0-9A-Fa-f]{2}[:-]){5}[0-9A-Fa-f]{2}\b')
            foreach ($m in $macMatches) {
                $normMac = $m.Value.ToLowerInvariant().Replace("-", ":")
                if ($normMac -notin $allowedMacs) {
                    $findings.Add([pscustomobject]@{ File = $relPath; Line = $lineNum; Rule = "MAC Address ($normMac)" })
                }
            }

            # 9. Non-example email address
            $emailMatches = [regex]::Matches($line, '\b[A-Za-z0-9._%+-]+@([A-Za-z0-9.-]+\.[A-Za-z]{2,})\b')
            foreach ($m in $emailMatches) {
                $domain = $m.Groups[1].Value.ToLowerInvariant()
                if ($domain -notin $allowedEmails) {
                    $findings.Add([pscustomobject]@{ File = $relPath; Line = $lineNum; Rule = "Non-Example Email Domain ($domain)" })
                }
            }

            # 10. Non-generic host user path
            $userMatches = [regex]::Matches($line, '(?i)(?:C:\\Users\\|/home/)([A-Za-z0-9._-]+)')
            foreach ($m in $userMatches) {
                $u = $m.Groups[1].Value.ToLowerInvariant()
                if ($u -notin $allowedUsers) {
                    $findings.Add([pscustomobject]@{ File = $relPath; Line = $lineNum; Rule = "Host Username Path ($u)" })
                }
            }

            # 11. Optional local user-supplied patterns (.secret-scan.local.txt)
            foreach ($pat in $localPatterns) {
                if ($line -match $pat) {
                    $findings.Add([pscustomobject]@{ File = $relPath; Line = $lineNum; Rule = "Local Custom Guard Pattern" })
                }
            }
        }
    }

    if ($findings.Count -gt 0) {
        Write-Host ""
        Write-Host "[secret-scan] FAILED: $($findings.Count) potential sensitive item(s) detected:" -ForegroundColor Red
        $findings | Format-Table -AutoSize | Out-String | Write-Host
        exit 1
    }

    Write-Output "[secret-scan] OK: Scanned $($targetFiles.Count) file(s) with 0 findings."
    exit 0
}
finally {
    Pop-Location
}
