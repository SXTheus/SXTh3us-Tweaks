<#
    SXTh3us Tweaks - https://github.com/SXTheus/SXTh3us-Tweaks

    Baixa o programa, confere a assinatura e abre. Uso no PowerShell, sem precisar de Administrador:
        irm https://raw.githubusercontent.com/SXTheus/SXTh3us-Tweaks/main/SXTh3us-Tweaks.ps1 | iex

    Fica em %LOCALAPPDATA%\Programs\SXTh3us Tweaks, com atalho no menu Iniciar. Se ja estiver la, so abre:
    dali em diante o proprio programa avisa quando ha versao nova.
    O autounattend.xml usa este mesmo arquivo no primeiro acesso, entao o pendrive nunca fica velho.

    Salve sem acentos e sem BOM: o irm | iex falha com BOM.
#>
$SXLauncher = {
    $ErrorActionPreference = 'Stop'
    $ProgressPreference = 'SilentlyContinue'   # sem isso o download fica muito mais lento
    # chave publica das atualizacoes, a mesma de app/update.pub
    $key = '4543533120000000731ff2d366fac38556c3f895206e54b665f7659a6c2f4223928351e48d7f6411a4d7cfc03141c27a9222c9989d48cff08f882d0b73e28386a7f67c6499f21d8a'
    $releases = 'https://github.com/SXTheus/SXTh3us-Tweaks/releases'
    $dir = Join-Path $env:LOCALAPPDATA 'Programs\SXTh3us Tweaks'
    $exe = Join-Path $dir 'SXTh3us-Tweaks.exe'
    $new = "$exe.new"
    function ConvertFrom-Hex([string]$Text) { , [byte[]]@(for ($i = 0; $i -lt $Text.Length; $i += 2) { [Convert]::ToByte($Text.Substring($i, 2), 16) }) }

    try {
        if (-not (Test-Path -LiteralPath $exe)) {
            Write-Host 'SXTh3us Tweaks: baixando...'
            [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
            New-Item -ItemType Directory -Force $dir | Out-Null

            # o aviso de versao e assinado: sem a assinatura certa, nada e baixado
            Invoke-WebRequest "$releases/latest/download/latest.json" -OutFile $new -UseBasicParsing
            $signed = [IO.File]::ReadAllText($new) | ConvertFrom-Json
            $cng = [Security.Cryptography.CngKey]::Import((ConvertFrom-Hex $key), [Security.Cryptography.CngKeyBlobFormat]::EccPublicBlob)
            $ec = New-Object Security.Cryptography.ECDsaCng $cng
            $ec.HashAlgorithm = [Security.Cryptography.CngAlgorithm]::Sha256
            if (-not $ec.VerifyData([Text.Encoding]::UTF8.GetBytes($signed.data), (ConvertFrom-Hex $signed.sig))) { throw 'a assinatura nao confere' }
            $release = $signed.data | ConvertFrom-Json
            if ($release.app -ne 'sxth3us-tweaks' -or $release.version -notmatch '^\d+\.\d+\.\d+$') { throw 'aviso de versao invalido' }

            Invoke-WebRequest "$releases/download/v$($release.version)/SXTh3us-Tweaks.exe" -OutFile $new -UseBasicParsing
            if ((Get-FileHash -LiteralPath $new -Algorithm SHA256).Hash -ne $release.sha256) { throw 'o arquivo baixado nao confere' }
            Move-Item -LiteralPath $new $exe -Force
        }
        $link = (New-Object -ComObject WScript.Shell).CreateShortcut((Join-Path $env:APPDATA 'Microsoft\Windows\Start Menu\Programs\SXTh3us Tweaks.lnk'))
        $link.TargetPath = $exe
        $link.WorkingDirectory = $dir
        $link.Save()
        # pelo Explorer, a janela abre sem administrador mesmo se este script tiver
        Start-Process explorer.exe "`"$exe`""
    } catch {
        Remove-Item -LiteralPath $new -Force -ErrorAction SilentlyContinue
        Write-Host "SXTh3us Tweaks: nao deu para abrir ($($_.Exception.Message))." -ForegroundColor Red
        Write-Host "Baixe em $releases/latest" -ForegroundColor Red
    }
}
& $SXLauncher
