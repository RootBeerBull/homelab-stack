<#
.SYNOPSIS
    Sends a formatted alert or update message to a Discord channel via Webhook.

.DESCRIPTION
    Resolves the webhook URL from -WebhookUrl, $env:DISCORD_WEBHOOK_URL, or a gitignored
    local `webhook.txt` alongside this script. Optional user/role mentions resolve from
    -Mention, $env:DISCORD_MENTION, or a gitignored local `mention.txt`.

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File ".\scripts\send-discord-alert.ps1" -Title "Daily Backup" -Message "Backup completed with 0 errors." -Level Success -TaskName "Nightly Backup"

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File ".\scripts\send-discord-alert.ps1" -Title "Weekly Audit" -MessageFile ".\out\summary.txt" -Level Warning -TaskName "Weekly Audit"
#>

[CmdletBinding()]
param(
    [string]$Message = "",

    [string]$MessageFile = "",

    [string]$Title = "Homelab Update",

    [ValidateSet("Info", "Success", "Warning", "Error")]
    [string]$Level = "Info",

    [string]$TaskName = "",

    [string]$Mention = "",

    [switch]$NoMention,

    [string]$WebhookUrl = ""
)

$ErrorActionPreference = "Stop"
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

if ([string]::IsNullOrWhiteSpace($WebhookUrl)) {
    if (-not [string]::IsNullOrWhiteSpace($env:DISCORD_WEBHOOK_URL)) {
        $WebhookUrl = $env:DISCORD_WEBHOOK_URL.Trim()
    } else {
        $configFile = Join-Path $PSScriptRoot "webhook.txt"
        if (Test-Path -LiteralPath $configFile) {
            $WebhookUrl = (Get-Content -LiteralPath $configFile -Raw).Trim()
        }
    }
}

if ([string]::IsNullOrWhiteSpace($WebhookUrl)) {
    throw "Discord webhook URL not found. Set DISCORD_WEBHOOK_URL or place the URL in $PSScriptRoot\webhook.txt."
}

$resolvedMention = ""
if (-not $NoMention) {
    if (-not [string]::IsNullOrWhiteSpace($Mention)) {
        $resolvedMention = $Mention.Trim()
    } elseif (-not [string]::IsNullOrWhiteSpace($env:DISCORD_MENTION)) {
        $resolvedMention = $env:DISCORD_MENTION.Trim()
    } else {
        $mentionFile = Join-Path $PSScriptRoot "mention.txt"
        if (Test-Path -LiteralPath $mentionFile) {
            $resolvedMention = (Get-Content -LiteralPath $mentionFile -Raw).Trim()
        }
    }

    if ($resolvedMention -match '^\d+$') {
        $resolvedMention = "<@$resolvedMention>"
    }
}

$colors = @{
    "Info"    = 3447003
    "Success" = 3066993
    "Warning" = 15105570
    "Error"   = 15158332
}

if (-not [string]::IsNullOrWhiteSpace($MessageFile)) {
    if (-not (Test-Path -LiteralPath $MessageFile)) {
        throw "Message file not found: $MessageFile"
    }
    $Message = (Get-Content -LiteralPath $MessageFile -Raw -Encoding UTF8).TrimEnd()
}

if ([string]::IsNullOrWhiteSpace($Message)) {
    throw "Either -Message or -MessageFile must be provided."
}

$safeMessage = $Message
if ($safeMessage.Length -gt 4000) {
    $safeMessage = $safeMessage.Substring(0, 3997) + "..."
}

$footerText = "Homelab Automation"
if (-not [string]::IsNullOrWhiteSpace($TaskName)) {
    $footerText = "Homelab | $TaskName"
}

$embed = @{
    title       = $Title
    description = $safeMessage
    color       = $colors[$Level]
    timestamp   = (Get-Date).ToUniversalTime().ToString("yyyy-MM-ddTHH:mm:ss.fffZ")
    footer      = @{
        text = $footerText
    }
}

$payload = @{
    username = "Homelab Bot"
    embeds   = @($embed)
}

if (-not [string]::IsNullOrWhiteSpace($resolvedMention)) {
    $payload["content"] = $resolvedMention
    $payload["allowed_mentions"] = @{
        parse = @("users", "roles")
    }
}

$json = $payload | ConvertTo-Json -Depth 6 -Compress
$bodyBytes = [System.Text.Encoding]::UTF8.GetBytes($json)

Invoke-RestMethod `
    -Uri $WebhookUrl `
    -Method Post `
    -ContentType "application/json; charset=utf-8" `
    -Body $bodyBytes | Out-Null

Write-Output "Discord alert sent successfully ([$Level] $Title)."
