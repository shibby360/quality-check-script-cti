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
    "QC_Template.pdf"
    "activation.bat"
    "LaptopTest.ps1"
)
$allBytes = New-Object System.Collections.Generic.List[object]
foreach ($file in $files) {
    $allBytes.Add((Invoke-WebRequest -Uri "https://github.com/shibby360/quality-check-script-cti/raw/refs/heads/main/$file" -UseBasicParsing).RawContentStream.ToArray())
}
$combhash = ""
# Loop through the list
foreach ($bytes in $allBytes) {
    $hash = [BitConverter]::ToString([System.Security.Cryptography.SHA256]::Create().ComputeHash($bytes)) -replace '-', ''
    $combhash += $hash
}
$combhash

$diskcomb = -join ($files | ForEach-Object {
    try {
        $bytes = [System.IO.File]::ReadAllBytes($_)
        [BitConverter]::ToString([System.Security.Cryptography.SHA256]::Create().ComputeHash($bytes)) -replace '-', ''
    } catch { "no hash" }
})
$diskcomb

if ($combhash -ne $diskcomb) {
    foreach ($file in $files) {
        Invoke-WebRequest -Uri "https://github.com/shibby360/quality-check-script-cti/raw/refs/heads/main/$file" -UseBasicParsing -OutFile "quality-check-script-cti/$file"
    }
}

pause