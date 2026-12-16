# Sets a new password for the existing app user, then runs init-db.ps1. Stores nothing on disk.
param(
    [string]$Server = 'fitwise-roi-db.mysql.database.azure.com',
    [string]$AdminUser = 'fitwiseadmin',
    [int]$Port = 3306,
    [string]$SslAccept = 'strict'
)
$ErrorActionPreference = 'Stop'

function Read-Secret($prompt) {
    $s = Read-Host $prompt -AsSecureString
    (New-Object System.Net.NetworkCredential('', $s)).Password
}

$adminPw = $env:MYSQL_ADMIN_PASSWORD
if (-not $adminPw) { $adminPw = Read-Secret "Password of $AdminUser" }
$appPw = $env:MYSQL_APP_PASSWORD
if (-not $appPw) { $appPw = Read-Secret 'NEW password for fitwise_app' }
if ($appPw -ceq $adminPw) { throw 'Choose a password different from the admin password.' }
if ($appPw -match '[^\x20-\x7E]') { throw 'Use English letters, digits and symbols only.' }

$env:MYSQL_PWD = $adminPw
try {
    $escaped = $appPw.Replace('\', '\\').Replace("'", "''")
    "ALTER USER 'fitwise_app'@'%' IDENTIFIED BY '$escaped';" |
        docker run --rm -i -e MYSQL_PWD mysql:8.4 mysql "-h$Server" "-P$Port" "-u$AdminUser" --ssl-mode=REQUIRED
    if ($LASTEXITCODE) { throw 'Password was not changed.' }
} finally { Remove-Item Env:MYSQL_PWD }
Write-Host 'Password of fitwise_app changed.'

$env:MYSQL_ADMIN_PASSWORD = $adminPw
$env:MYSQL_APP_PASSWORD = $appPw
try {
    & "$PSScriptRoot\init-db.ps1" -Server $Server -AdminUser $AdminUser -Port $Port -SslAccept $SslAccept
} finally { Remove-Item Env:MYSQL_ADMIN_PASSWORD, Env:MYSQL_APP_PASSWORD }
