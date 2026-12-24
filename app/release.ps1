# Prepara uma versão para publicar: compila, assina e deixa tudo em app\dist. Não envia nada para a internet.
#   .\release.ps1 -NewKey                        cria a chave de assinatura (uma vez só)
#   .\release.ps1 -Pt 'O que mudou' -En 'What changed'
# A chave fica fora do projeto. Quem tem a chave consegue atualizar o app de todo mundo: nunca publique, e guarde uma cópia.
# Sem ela, quem já instalou não recebe mais atualização.
param(
    [switch]$NewKey,
    [string]$Pt, [string]$En,
    [string]$KeyDir = "$env:USERPROFILE\SXTh3us-chave",
    [string]$PubFile = "$PSScriptRoot\update.pub",
    [string]$OutDir = "$PSScriptRoot\dist",
    [string]$Exe   # usa um exe já compilado (para teste)
)
$ErrorActionPreference = 'Stop'
$keyFile = Join-Path $KeyDir 'update.key'
$private = [Security.Cryptography.CngKeyBlobFormat]::EccPrivateBlob
$public = [Security.Cryptography.CngKeyBlobFormat]::EccPublicBlob
function ConvertTo-Hex([byte[]]$Bytes) { -join ($Bytes | ForEach-Object { $_.ToString('x2') }) }
function Write-Text($Path, $Text) { [IO.File]::WriteAllText($Path, $Text, [Text.UTF8Encoding]::new($false)) }

if ($NewKey) {
    if (Test-Path $keyFile) { throw "Já existe uma chave em $keyFile. Trocar a chave corta a atualização de quem já instalou." }
    $p = [Security.Cryptography.CngKeyCreationParameters]::new()
    $p.ExportPolicy = 'AllowPlaintextExport'
    $key = [Security.Cryptography.CngKey]::Create([Security.Cryptography.CngAlgorithm]::ECDsaP256, [NullString]::Value, $p)   # sem nome: a chave não fica registrada no Windows
    New-Item -ItemType Directory -Force $KeyDir | Out-Null
    Write-Text $keyFile ([Convert]::ToBase64String($key.Export($private)))
    Write-Text $PubFile (ConvertTo-Hex $key.Export($public))
    "Chave criada em $keyFile. Guarde uma cópia fora deste PC."
    return
}

if (-not (Test-Path $keyFile)) { throw "Falta a chave em $keyFile. Rode com -NewKey na primeira vez, ou traga a cópia guardada." }
$key = [Security.Cryptography.CngKey]::Import([Convert]::FromBase64String([IO.File]::ReadAllText($keyFile)), $private)
if ((ConvertTo-Hex $key.Export($public)) -ne [IO.File]::ReadAllText($PubFile).Trim()) { throw 'A chave não é a mesma do update.pub.' }
if (-not $Pt -or -not $En) { throw 'Diga o que mudou em -Pt e -En.' }
$version = [regex]::Match([IO.File]::ReadAllText("$PSScriptRoot\Cargo.toml"), '(?m)^version = "([^"]+)"').Groups[1].Value

if (-not $Exe) {
    if ($version -notmatch '^\d+\.\d+\.\d+$') { throw "A versão $version é de teste. Acerte no Cargo.toml antes de publicar." }
    Push-Location $PSScriptRoot
    try {
        cmd /c 'cargo test 2>&1'; if ($LASTEXITCODE) { throw 'Os testes falharam.' }
        cmd /c 'cargo build --release 2>&1'; if ($LASTEXITCODE) { throw 'Não compilou.' }
    } finally { Pop-Location }
    $Exe = "$PSScriptRoot\target\release\sxth3us-tweaks.exe"
}

New-Item -ItemType Directory -Force $OutDir | Out-Null
$final = Join-Path $OutDir 'SXTh3us-Tweaks.exe'
Copy-Item $Exe $final -Force
$sha = (Get-FileHash $final -Algorithm SHA256).Hash.ToLower()
$data = [ordered]@{ app = 'sxth3us-tweaks'; version = $version; size = (Get-Item $final).Length; sha256 = $sha; notes = @($Pt, $En) } | ConvertTo-Json -Compress
$ec = [Security.Cryptography.ECDsaCng]::new($key)
$ec.HashAlgorithm = [Security.Cryptography.CngAlgorithm]::Sha256
$sig = ConvertTo-Hex $ec.SignData([Text.Encoding]::UTF8.GetBytes($data))
Write-Text (Join-Path $OutDir 'latest.json') ([ordered]@{ data = $data; sig = $sig } | ConvertTo-Json -Compress)
"Pronto em ${OutDir}: SXTh3us-Tweaks.exe e latest.json"
"Tag da versão: v$version"
"SHA-256: $sha"
