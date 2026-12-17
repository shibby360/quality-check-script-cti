@echo off
:: updates and downloads
:: does not automatically clean stale files
powershell -NoProfile -Command "$s = (Get-Content -LiteralPath '%~f0' -Raw) -split ':PS1\r?\n', 2; Invoke-Expression $s[1]"
exit /b

:PS1
$files = @(
    "tools/keyboard-tester.html",
    "tools/libiconv2.dll",
    "tools/mic-test-offline.html",
    "tools/pdftk.exe",
    "tools/QC_Template.pdf",
    "tools/xxhsum.exe"
    "activation.bat"
    "LaptopTest.ps1"
)
$allBytes = New-Object System.Collections.Generic.List[object]
foreach ($file in $files) {
    $allBytes.Add((Invoke-WebRequest -Uri "https://github.com/shibby360/quality-check-script-cti/raw/refs/heads/main/$file" -UseBasicParsing).RawContentStream.ToArray())
}
$combhash = @()
foreach ($bytes in $allBytes) {
    $hash = [BitConverter]::ToString([System.Security.Cryptography.SHA256]::Create().ComputeHash($bytes)) -replace '-', ''
    $combhash += $hash
}
$combhash

$diskcomb = ($files | ForEach-Object {
    try {
        $bytes = [System.IO.File]::ReadAllBytes($_)
        [BitConverter]::ToString([System.Security.Cryptography.SHA256]::Create().ComputeHash($bytes)) -replace '-', ''
    } catch { "no hash" }
})
$diskcomb

New-Item -Path "./tools" -ItemType Directory -Force | Out-Null
for ($i = 0; $i -lt $files.Count; $i++) {
    if ($combhash[$i] -ne $diskcomb[$i]) {
        $file = $files[$i]
        Invoke-WebRequest -Uri "https://github.com/shibby360/quality-check-script-cti/raw/refs/heads/main/$file" -UseBasicParsing -OutFile "$file"
    }
}

pause