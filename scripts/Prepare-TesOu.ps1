# Windows PowerShell 5.1. No network access. Run once on a trusted PC.
param([switch]$SelfTest)
$ErrorActionPreference = 'Stop'
$folder = Join-Path $env:LOCALAPPDATA 'TesOu-Signature'
if ($SelfTest) { $folder = Join-Path ([IO.Path]::GetTempPath()) ([Guid]::NewGuid().ToString()) }
if (Test-Path $folder) { throw "Dossier deja present. Ne remplacez pas la cle : $folder" }
$random = [byte[]]::new(32)
$rng = [Security.Cryptography.RandomNumberGenerator]::Create()
$rng.GetBytes($random)
$rng.Dispose()
$password = [Convert]::ToBase64String($random)
$rsa = [Security.Cryptography.RSACng]::new(3072)
try {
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
    if ($SelfTest) {
        $env:DEMO_PASS = $password
        try {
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
