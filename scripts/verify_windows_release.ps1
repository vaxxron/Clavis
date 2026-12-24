# Read-only validation. Pass the approved certificate thumbprint in CI.
[CmdletBinding()]
param(
    [string]$Manifest = (Join-Path $PSScriptRoot '..\server_updates\version.json'),
    [string]$Installer,
    [ValidatePattern('^[0-9A-Fa-f]{40}$')]
    [string]$PublisherThumbprint
)

$ErrorActionPreference = 'Stop'
$manifestData = Get-Content -LiteralPath $Manifest -Encoding UTF8 -Raw | ConvertFrom-Json
$release = if ($manifestData.PSObject.Properties['windows'] -and $manifestData.windows) {
    $manifestData.windows
} else {
    $manifestData
}
$url = [uri]$release.download_url
if (-not $url.IsAbsoluteUri -or $url.Scheme -ne 'https' -or $url.UserInfo) {
    throw 'The download URL must use HTTPS and contain no credentials.'
}
$fileName = [IO.Path]::GetFileName($url.AbsolutePath)
if ($fileName -notmatch '^[A-Za-z0-9_.+-]+\.exe$' -or $release.sha256 -notmatch '^[a-fA-F0-9]{64}$') {
    throw 'Invalid installer filename or SHA-256 in manifest.'
}
if (-not $Installer) {
    $Installer = Join-Path (Join-Path $PSScriptRoot '..\dist') $fileName
}
$hash = Get-FileHash -LiteralPath $Installer -Algorithm SHA256
$signature = Get-AuthenticodeSignature -LiteralPath $hash.Path
$signer = if ($null -ne $signature.SignerCertificate) { $signature.SignerCertificate.Thumbprint } else { $null }
$valid = $signature.Status -eq 'Valid' -and $hash.Hash -eq $release.sha256
if ($PublisherThumbprint) {
    $valid = $valid -and ($null -ne $signer) -and ($signer -eq $PublisherThumbprint)
} else {
    Write-Warning 'PublisherThumbprint was not supplied; specify it in CI to pin the expected signer.'
}

[pscustomobject]@{
    Installer = $hash.Path
    ManifestVersion = $release.version
    ExpectedSHA256 = $release.sha256
    ActualSHA256 = $hash.Hash
    Signature = $signature.Status
    SignerThumbprint = $signer
    Passed = $valid
} | Format-List

if (-not $valid) { throw 'Windows release verification failed.' }
