# Migration and first seed for an existing database and app user.
# Creates no users, deletes no existing data, writes no secrets to disk.
param(
    [string]$Server = 'fitwise-roi-db.mysql.database.azure.com',
    [string]$Database = 'fitwise',
    [string]$AdminUser = 'fitwiseadmin',
    [string]$AppUser = 'fitwise_app',
    [string]$Image = 'ghcr.io/roibub/fitwise:c6c37daa',
    [int]$Port = 3306,
    [string]$SslAccept = 'strict'
)
$ErrorActionPreference = 'Stop'

function Read-Secret($prompt) {
    $s = Read-Host $prompt -AsSecureString
    (New-Object System.Net.NetworkCredential('', $s)).Password
}
function Invoke-Sql($user, $password, $sql) {
    $env:MYSQL_PWD = $password
    try {
        $out = $sql | docker run --rm -i -e MYSQL_PWD mysql:8.4 mysql "-h$Server" "-P$Port" "-u$user" --ssl-mode=REQUIRED -N $Database
        if ($LASTEXITCODE) { throw "Login or query failed for $user" }
        $out
    } finally { Remove-Item Env:MYSQL_PWD }
}
# Percent-encodes the password: unencoded special characters cause Prisma P1000.
function Get-Url($user, $password) {
    "mysql://${user}:$([uri]::EscapeDataString($password))@${Server}:$Port/${Database}?sslaccept=$SslAccept"
}

$adminPw = $env:MYSQL_ADMIN_PASSWORD
if (-not $adminPw) { $adminPw = Read-Secret "Password of $AdminUser" }
$appPw = $env:MYSQL_APP_PASSWORD
if (-not $appPw) { $appPw = Read-Secret "Password of $AppUser" }

# check both passwords before changing anything
Invoke-Sql $AdminUser $adminPw 'SELECT 1;' | Out-Null
Invoke-Sql $AppUser $appPw 'SELECT 1;' | Out-Null

$env:DATABASE_URL = Get-Url $AdminUser $adminPw
docker run --rm -e DATABASE_URL $Image npx prisma migrate deploy
if ($LASTEXITCODE) { Remove-Item Env:DATABASE_URL; throw 'migration failed' }
$env:DATABASE_URL = Get-Url $AppUser $appPw

$rows = Invoke-Sql $AppUser $appPw 'SELECT (SELECT COUNT(*) FROM users) + (SELECT COUNT(*) FROM exercises) + (SELECT COUNT(*) FROM food_items);'
if ([int]$rows -ne 0) {
    Write-Host "Database already has data ($rows rows): seed skipped."
} else {
    if ($null -eq $env:SEED_ADMIN_PASSWORD) {
        $env:SEED_ADMIN_PASSWORD = Read-Secret 'Password for demo admin/manager (Enter = random)'
    }
    try {
        docker run --rm -e DATABASE_URL -e SEED_ADMIN_PASSWORD $Image node prisma/seed.js
        if ($LASTEXITCODE) { throw 'seed failed' }
    } finally { Remove-Item Env:SEED_ADMIN_PASSWORD -ErrorAction SilentlyContinue }
}

$b = New-Object byte[] 48
[System.Security.Cryptography.RandomNumberGenerator]::Create().GetBytes($b)
$env:JWT_SECRET = -join ($b | ForEach-Object { $_.ToString('x2') })
Write-Host 'Done. DATABASE_URL and JWT_SECRET are set in this PowerShell window only.'
