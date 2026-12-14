# Windows PowerShell 5.1. GitHub via -Publish only. Run on a trusted PC.
param([switch]$SelfTest, [switch]$Publish, [switch]$ChooseBackup)
if ($SelfTest -and $Publish) { throw "Options incompatibles" }
$ErrorActionPreference = 'Stop'
$folder = Join-Path $env:LOCALAPPDATA 'TesOu-Signature'
if ($SelfTest) { $folder = Join-Path ([IO.Path]::GetTempPath()) ([Guid]::NewGuid().ToString()) }
function Test-TesOuBackup([string]$Source, [string]$Copy) {
    $file = Get-Item -LiteralPath $Copy -ErrorAction Stop
    if ($file.FullName -eq $Source -or $file.PSIsContainer) { return $false }
    return (Get-FileHash -LiteralPath $Source).Hash -eq (Get-FileHash -LiteralPath $file.FullName).Hash
}

function Copy-TesOuBackup([string]$Source, [string]$Destination) {
    if (![IO.File]::Exists($Destination)) {
        [IO.File]::Copy($Source, $Destination, $false)
    }
    if (!(Test-TesOuBackup $Source $Destination)) {
        throw 'Fichier different ou original selectionne. Aucun remplacement. Choisissez un autre dossier.'
    }
}

function Select-TesOuBackup([string]$Source) {
    Add-Type -AssemblyName System.Windows.Forms
    $dialog = New-Object System.Windows.Forms.FolderBrowserDialog
    try {
        $dialog.Description = 'Choisissez un dossier sur un support externe chiffre pour la copie de TesOu.p12.'
        if ($dialog.ShowDialog() -ne [System.Windows.Forms.DialogResult]::OK) {
            throw 'Sauvegarde annulee. Relancez TesOu.cmd pour reprendre.'
        }
        $destination = Join-Path $dialog.SelectedPath 'TesOu.p12'
        Copy-TesOuBackup $Source $destination
    } finally { $dialog.Dispose() }
}

function Get-TesOuPlan([string[]]$Names, [string[]]$Pins, [string]$Expected) {
    if ($Pins.Count -gt 1 -or ($Pins.Count -eq 1 -and $Pins[0] -ne $Expected)) {
        throw 'Empreinte GitHub differente. Aucun remplacement.'
    }
    if ($Names -contains 'TESOU_SIGNING_B64') {
        if (!$Pins.Count) { throw 'Secret existant sans empreinte. Verification manuelle requise.' }
        return 'existing'
    }
    if ($Pins.Count) { return 'secret' }
    return 'both'
}

function Publish-TesOuKey {
    $repo = 'github.com/matthieubraconnier/tesou'
    $gh = (Get-Command gh.exe -CommandType Application -ErrorAction Stop).Source
    $base = 'repos/matthieubraconnier/tesou/actions'
    $names = @(& $gh api --hostname github.com --paginate "$base/secrets" --jq '.secrets[].name')
    if ($LASTEXITCODE) { throw 'Lecture des noms de secrets impossible.' }
    $pins = @(& $gh api --hostname github.com --paginate "$base/variables" --jq '.variables[] | [.name,.value] | @tsv' |
        ForEach-Object { if ($_ -match '^TESOU_CERT_SHA256\t(.*)$') { $Matches[1] } })
    if ($LASTEXITCODE) { throw 'Lecture des variables impossible.' }
    $plan = Get-TesOuPlan $names $pins $fingerprint
    if ($plan -eq 'existing') {
        Write-Host 'Empreinte identique et secret present. Contenu du secret non verifiable. Aucun changement.'
        return
    }
    Write-Host "Destination GitHub Actions : $repo"
    if ((Read-Host 'Tapez TESOU pour enregistrer la cle de signature comme secret GitHub') -cne 'TESOU') { return }
    if ($plan -eq 'both') {
        & $gh variable set TESOU_CERT_SHA256 --repo $repo --body $fingerprint
        if ($LASTEXITCODE) { throw 'Echec enregistrement empreinte.' }
    }
    ($password + ':' + [Convert]::ToBase64String($pfx)) | & $gh secret set TESOU_SIGNING_B64 --repo $repo
    if ($LASTEXITCODE) { throw 'Echec enregistrement du secret. Relancez avec la meme cle.' }
    Write-Host 'Secret enregistre. La signature sera verifiee lors de la compilation.'
}

$rsa = $null
$cert = $null
$keyPath = Join-Path $folder 'TesOu.p12'
try {
    if (Test-Path -LiteralPath $folder) {
        Write-Host "Reprise de la cle existante. Aucune nouvelle cle ne sera creee."
    } else {
        $random = [byte[]]::new(32)
        $rng = [Security.Cryptography.RandomNumberGenerator]::Create()
        $rng.GetBytes($random)
        $rng.Dispose()
        $password = [Convert]::ToBase64String($random)
        $rsa = [Security.Cryptography.RSACng]::new(3072)
        $request = [Security.Cryptography.X509Certificates.CertificateRequest]::new(
        'CN=TesOu Android', $rsa, [Security.Cryptography.HashAlgorithmName]::SHA256,
        [Security.Cryptography.RSASignaturePadding]::Pkcs1)
        $now = [DateTimeOffset]::UtcNow
        $cert = $request.CreateSelfSigned($now.AddDays(-1), $now.AddYears(35))
        $cert.FriendlyName = 'tesou'
        $pfx = $cert.Export([Security.Cryptography.X509Certificates.X509ContentType]::Pfx, $password)
        $hash = [Security.Cryptography.SHA256]::Create()
        $fingerprint = [BitConverter]::ToString($hash.ComputeHash($cert.RawData)).Replace('-', '').ToLowerInvariant()
        $hash.Dispose()
        New-Item -ItemType Directory -Path $folder | Out-Null
        [IO.File]::WriteAllBytes((Join-Path $folder 'TesOu.p12'), $pfx)
        Set-Content -Path (Join-Path $folder 'empreinte.txt') -Value $fingerprint -Encoding Ascii
        $secure = ConvertTo-SecureString $password -AsPlainText -Force
        $secure | ConvertFrom-SecureString | Set-Content -Path (Join-Path $folder 'mot-de-passe.dpapi')
    }
    # Reopen the saved files even on first use, including in the disposable test.
    $pfx = [IO.File]::ReadAllBytes($keyPath)
    $fingerprint = (Get-Content -Raw -LiteralPath (Join-Path $folder 'empreinte.txt')).Trim()
    $saved = Get-Content -LiteralPath (Join-Path $folder 'mot-de-passe.dpapi') | ConvertTo-SecureString
    $password = [Net.NetworkCredential]::new('', $saved).Password
    $check = [Security.Cryptography.X509Certificates.X509Certificate2]::new(
        $pfx, $password, [Security.Cryptography.X509Certificates.X509KeyStorageFlags]::EphemeralKeySet)
    $sha = [Security.Cryptography.SHA256]::Create()
    try {
        $actual = [BitConverter]::ToString($sha.ComputeHash($check.RawData)).Replace('-', '')
        if (!$check.HasPrivateKey -or $actual -ne $fingerprint) { throw 'Cle ou empreinte incorrecte. Arret.' }
    } finally { $check.Dispose(); $sha.Dispose() }
    if ($SelfTest) {
        $env:DEMO_PASS = $password
        try {
            $present = @('TESOU_SIGNING_B64')
            if ((Get-TesOuPlan @() @() $fingerprint) -ne 'both') { throw 'New plan failed' }
            if ((Get-TesOuPlan @() @($fingerprint) $fingerprint) -ne 'secret') { throw 'Resume failed' }
            if ((Get-TesOuPlan $present @($fingerprint) $fingerprint) -ne 'existing') { throw 'Existing failed' }
            foreach ($pin in @('wrong', 'missing')) {
                $blocked = $false
                $pins = @()
                if ($pin -eq 'wrong') { $pins = @('wrong') }
                try { Get-TesOuPlan $present $pins $fingerprint | Out-Null } catch { $blocked = $true }
                if (!$blocked) { throw 'Conflict accepted' }
            }
            $copy = Join-Path $folder 'backup.p12'
            Copy-TesOuBackup $keyPath $copy
            Copy-TesOuBackup $keyPath $copy
            if (!(Test-TesOuBackup $keyPath $copy)) { throw 'Valid backup rejected' }
            if (Test-TesOuBackup $keyPath $keyPath) { throw 'Original accepted as backup' }
            [IO.File]::WriteAllBytes($copy, [byte[]]@(1,2))
            if (Test-TesOuBackup $keyPath $copy) { throw 'Damaged backup accepted' }
            $blocked = $false
            try { Copy-TesOuBackup $keyPath $copy } catch { $blocked = $true }
            if (!$blocked -or (Get-Item $copy).Length -ne 2) { throw 'Backup overwritten' }
            @'
import java.io.*;
import java.nio.file.*;
import java.security.*;
class Check {
  public static void main(String[] args) throws Exception {
    char[] pw = System.getenv("DEMO_PASS").toCharArray();
    KeyStore ks = KeyStore.getInstance(new File(args[0]), pw);
    String alias = ks.aliases().nextElement();
    if (!(ks.getKey(alias,pw) instanceof PrivateKey)) throw new Exception("Missing private key");
    Files.write(Path.of(args[1]),ks.getCertificate(alias).getEncoded());
  }
}
'@ | Set-Content -Encoding Ascii (Join-Path $folder 'Check.java')
            & java (Join-Path $folder 'Check.java') (Join-Path $folder 'TesOu.p12') (Join-Path $folder 'demo.der')
            if ($LASTEXITCODE -ne 0) { throw "Java import failed" }
            if ((Get-FileHash (Join-Path $folder "demo.der")).Hash -ne $fingerprint) { throw "Wrong fingerprint" }
        } finally {
            Remove-Item Env:DEMO_PASS
            Remove-Item -Recurse -Force $folder
        }
        return
    }
    Write-Host "Empreinte publique TESOU_CERT_SHA256 = $fingerprint"
    Write-Host "Cle privee dans $folder. Conservez une copie chiffree du .p12 et le mot de passe dans votre gestionnaire."
    if ($ChooseBackup) {
        Select-TesOuBackup $keyPath
    } else {
        Write-Host "Copiez TesOu.p12 sur un support chiffre externe. Ne partagez jamais ce fichier."
        $backup = (Read-Host 'Collez le chemin complet de la copie de TesOu.p12').Trim().Trim('"')
        if (!(Test-TesOuBackup $keyPath $backup)) { throw 'Copie non valide. Verifiez la sauvegarde et relancez le script.' }
    }
    Write-Host 'Copie verifiee. Desactivez historique et synchronisation du presse-papiers.'
    Read-Host 'Entree pour copier le mot de passe dans le presse-papiers' | Out-Null
    try {
        Set-Clipboard -Value $password
        Read-Host 'Enregistrez-le dans votre gestionnaire. Entree pour vider le presse-papiers' | Out-Null
    } finally { Set-Clipboard -Value ' ' }
    if ($Publish) { Publish-TesOuKey }
    else { Write-Host 'Sauvegarde locale terminee. Option -Publish pour configurer GitHub.' }
} finally {
    if ($rsa) { $rsa.Dispose() }
    if ($cert) { $cert.Dispose() }
    Remove-Variable password, pfx, secure, random -ErrorAction SilentlyContinue
}
