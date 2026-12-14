# Windows PowerShell 5.1. No network access. Run once on a trusted PC.
$ErrorActionPreference = 'Stop'
$folder = Join-Path $env:LOCALAPPDATA 'TesOu-Signature'
if (Test-Path $folder) { throw "Dossier deja present. Ne remplacez pas la cle : $folder" }
$random = [byte[]]::new(32)
$rng = [Security.Cryptography.RandomNumberGenerator]::Create()
$rng.GetBytes($random)
$rng.Dispose()
$password = [Convert]::ToBase64String($random)
$rsa = [Security.Cryptography.RSA]::Create()
$rsa.KeySize = 3072
try {
    $request = [Security.Cryptography.X509Certificates.CertificateRequest]::new(
        'CN=TesOu Android', $rsa, [Security.Cryptography.HashAlgorithmName]::SHA256,
        [Security.Cryptography.RSASignaturePadding]::Pkcs1)
    $now = [DateTimeOffset]::UtcNow
    $cert = $request.CreateSelfSigned($now.AddDays(-1), $now.AddYears(35))
    $pfx = $cert.Export([Security.Cryptography.X509Certificates.X509ContentType]::Pfx, $password)
    $hash = [Security.Cryptography.SHA256]::Create()
    $fingerprint = [BitConverter]::ToString($hash.ComputeHash($cert.RawData)).Replace('-', '').ToLowerInvariant()
    $hash.Dispose()
    New-Item -ItemType Directory -Path $folder | Out-Null
    [IO.File]::WriteAllBytes((Join-Path $folder 'TesOu.p12'), $pfx)
    Set-Content -Path (Join-Path $folder 'empreinte.txt') -Value $fingerprint -Encoding Ascii
    $secure = ConvertTo-SecureString $password -AsPlainText -Force
    $secure | ConvertFrom-SecureString | Set-Content -Path (Join-Path $folder 'mot-de-passe.dpapi')
    Write-Host "Empreinte publique TESOU_CERT_SHA256 = $fingerprint"
    Write-Host "Cle privee dans $folder. Conservez une copie chiffree du .p12 et le mot de passe dans votre gestionnaire."
    Read-Host 'Entree pour copier le mot de passe dans le presse-papiers' | Out-Null
    try {
        Set-Clipboard -Value $password
        Read-Host 'Enregistrez-le dans votre gestionnaire. Entree pour copier le secret GitHub TESOU_SIGNING_B64' | Out-Null
        Set-Clipboard -Value ($password + ':' + [Convert]::ToBase64String($pfx))
        Read-Host 'Collez dans le secret GitHub uniquement. Entree pour vider le presse-papiers' | Out-Null
    } finally { Set-Clipboard -Value ' ' }
} finally {
    $rsa.Dispose()
    if ($cert) { $cert.Dispose() }
    Remove-Variable password, pfx, secure, random -ErrorAction SilentlyContinue
}
