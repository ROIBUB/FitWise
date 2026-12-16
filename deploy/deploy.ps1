# The whole deployment in one run. Asks for passwords, stores nothing on disk.
$ErrorActionPreference = 'Stop'
Set-Location (Split-Path $PSScriptRoot)

function Assert-Ok($what) { if ($LASTEXITCODE) { throw "$what failed" } }

if (-not $env:AZURE_CONFIG_DIR) { $env:AZURE_CONFIG_DIR = "$env:LOCALAPPDATA\azure-cli-config" }
az account show -o none; Assert-Ok 'Azure login check (run: az login)'

try {
    Write-Host "`n== Step 1/4: database"
    & "$PSScriptRoot\reset-app-password.ps1"

    Write-Host "`n== Step 2/4: keys"
    $t = Read-Host 'GitHub token (read:packages)' -AsSecureString
    $env:GHCR_TOKEN = (New-Object System.Net.NetworkCredential('', $t)).Password
    $line = Get-Content backend\.env | Where-Object { $_ -match '^\s*GEMINI_API_KEY\s*=' } | Select-Object -First 1
    if (-not $line) { throw 'GEMINI_API_KEY not found in backend\.env' }
    $env:GEMINI_API_KEY = ($line -split '=', 2)[1].Trim().Trim('"', "'")

    Write-Host "`n== Step 3/4: deploy"
    az deployment group what-if -g rg-fitwise -p deploy/main.bicepparam; Assert-Ok 'what-if'
    if ((Read-Host 'Only "fitwise" should be created. Type yes to deploy') -ne 'yes') { throw 'Cancelled' }
    $url = az deployment group create -g rg-fitwise -p deploy/main.bicepparam --query properties.outputs.url.value -o tsv
    Assert-Ok 'deployment'

    Write-Host "`n== Step 4/4: database firewall (many addresses, this takes a while)"
    $ips = @(az resource show -g rg-fitwise -n fitwise --resource-type Microsoft.App/containerApps --query properties.outboundIpAddresses -o tsv)
    Assert-Ok 'reading outbound addresses'
    $i = 0
    foreach ($ip in $ips) {
        $i++
        Write-Progress -Activity 'Firewall rules' -Status "$i of $($ips.Count)" -PercentComplete (100 * $i / $ips.Count)
        az mysql flexible-server firewall-rule create -g rg-fitwise -n fitwise-roi-db -r "aca-$i" --start-ip-address $ip --end-ip-address $ip -o none
        Assert-Ok "firewall rule $i"
    }
    Write-Host "`nDeployed: $url"
} finally {
    Remove-Item Env:GHCR_TOKEN, Env:GEMINI_API_KEY, Env:DATABASE_URL, Env:JWT_SECRET -ErrorAction SilentlyContinue
}
