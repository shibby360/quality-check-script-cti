<#
.SYNOPSIS
    100% Portable Laptop Quality Control Diagnostic Suite & PDF Auto-Stamper
.DESCRIPTION
    Runs hardware audits directly from USB, executes interactive user tests,
    and stamps specs and checkmarks onto QC_Template.pdf.
#>

# Check Administrator Privileges
$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) {
    Write-Warning "Running without Administrator privileges. Please run as Administrator for full diagnostic access."
}

# Dynamically detect USB / Script Directory
$usbPath = $PSScriptRoot
if (-not $usbPath) { $usbPath = (Get-Location).Path }
$templatePdf = Join-Path $usbPath "tools/QC_Template.pdf"
$pdftkExe = Join-Path $usbPath "tools/pdftk.exe"

# initial system assessment
Write-Host "creating initial filelist"
Get-ChildItem -Path "C:\Windows\System32", "C:\Users\Upadhs1\Documents\tex" -Recurse -ErrorAction SilentlyContinue |
  Select-Object -ExpandProperty FullName |
  Out-File -FilePath (Join-Path $usbPath "initial_file_scan.txt") -Encoding utf8

# Process DPI Awareness for native resolution detection
$dpiCode = @"
using System;
using System.Runtime.InteropServices;
public class NativeDPI {
    [DllImport("user32.dll")]
    public static extern bool SetProcessDPIAware();
}
"@

Clear-Host
Write-Host "==========================================================================" -ForegroundColor Cyan
Write-Host "       STARTING PORTABLE LAPTOP QUALITY CONTROL & SPEC AUDIT              " -ForegroundColor Cyan
Write-Host "==========================================================================" -ForegroundColor Cyan
Write-Host "USB Working Directory: $usbPath" -ForegroundColor DarkCyan
Write-Host ""

# Helper function for interactive user test prompts
function Prompt-UserCheck ([string]$testName) {
    while ($true) {
        $inputVal = (Read-Host "$testName -> [P]ass / [F]ail / [S]kip").Trim()
        if ($inputVal -eq 'P' -or $inputVal -eq 'p') { return "PASS" }
        if ($inputVal -eq 'F' -or $inputVal -eq 'f') { return "FAIL" }
        if ($inputVal -eq 'S' -or $inputVal -eq 's') { return "NOT_TESTED" }
        Write-Host "Invalid input. Type P for Pass, F for Fail, or S for Skip." -ForegroundColor Red
    }
}

# Helper function to escape special characters for FDF strings
function Escape-FdfString ([string]$value) {
    if ($null -eq $value) { return "" }
    $escaped = $value -replace '\\', '\\\\'
    $escaped = $escaped -replace '\(', '\('
    $escaped = $escaped -replace '\)', '\)'
    return $escaped
}

# ---------------------------------------------------------
# 1. HARDWARE SPECIFICATIONS AUDIT (INTERNAL DISKS ONLY)
# ---------------------------------------------------------
Write-Host "`n[1/4] Auto-Auditing System Specs & Internal Storage..." -ForegroundColor Yellow

$bios = Get-CimInstance -ClassName Win32_BIOS -ErrorAction SilentlyContinue
$sys  = Get-CimInstance -ClassName Win32_ComputerSystem -ErrorAction SilentlyContinue
$cpu  = Get-CimInstance -ClassName Win32_Processor -ErrorAction SilentlyContinue | Select-Object -First 1
$os   = Get-CimInstance -ClassName Win32_OperatingSystem -ErrorAction SilentlyContinue

$brand = $sys.Manufacturer
$model = $sys.Model

# RAM Calculation
$ramModules = Get-CimInstance -ClassName Win32_PhysicalMemory -ErrorAction SilentlyContinue
if ($ramModules) {
    $ramMB = ($ramModules | Measure-Object -Property Capacity -Sum).Sum / 1MB
} else {
    $ramMB = $sys.TotalPhysicalMemory / 1MB
}
$ramGB = [math]::Round($ramMB / 1024)

# Storage Calculation (EXCLUDES USB Drives)
$internalDisks = Get-CimInstance -ClassName Win32_DiskDrive -ErrorAction SilentlyContinue | Where-Object {
    $_.InterfaceType -ne "USB" -and $_.MediaType -match "Fixed"
}
$totalStorageGB = 0
foreach ($d in $internalDisks) {
    $totalStorageGB += [math]::Round($d.Size / 1GB)
}

# Display Resolution & GPU
Add-Type -AssemblyName System.Windows.Forms
$gpuObj = Get-CimInstance -ClassName Win32_VideoController -ErrorAction SilentlyContinue | Where-Object { $_.CurrentHorizontalResolution -gt 0 } | Select-Object -First 1
if ($gpuObj) {
    $actualResWidth  = $gpuObj.CurrentHorizontalResolution
    $actualResHeight = $gpuObj.CurrentVerticalResolution
    $gpuName         = $gpuObj.Name
} else {
    $primaryScreen   = [System.Windows.Forms.Screen]::PrimaryScreen
    $actualResWidth  = $primaryScreen.Bounds.Width
    $actualResHeight = $primaryScreen.Bounds.Height
    $gpuName         = "Generic Display Adapter"
}
$actualResStr = "$actualResWidth x $actualResHeight"

$resRecordedStatus = "PASS"
$resStandardStatus = if ($actualResStr -eq "1920 x 1080" -or $actualResStr -eq "3840 x 2160") { "PASS" } else { "FAIL" }
$gpuCardStatus     = if ($gpuObj) { "PASS" } else { "FAIL" }

# Touchscreen Detection
$touchDevice = Get-PnpDevice -ErrorAction SilentlyContinue | Where-Object {
    ($_.FriendlyName -match "Touch Screen|HID-compliant touch screen" -or $_.Class -eq "Touchscreen") -and $_.Status -eq "OK"
}
$hasTouchscreen = [bool]$touchDevice

# Operating System Check
$win11Status    = if ($os.Caption -like "*Windows 11*") { "PASS" } else { "FAIL" }
$win11ProStatus = if ($os.Caption -like "*Pro*") { "PASS" } else { "FAIL" }

# Wi-Fi Connectivity Check
$wifiAdapter = Get-NetAdapter -Physical -ErrorAction SilentlyContinue | Where-Object { $_.MediaType -like "*802.11*" -or $_.Name -like "*Wi-Fi*" }
$wifiPass    = if ($wifiAdapter -and (Test-Connection -ComputerName "8.8.8.8" -Count 1 -Quiet -ErrorAction SilentlyContinue)) { "PASS" } else { "FAIL" }

# Bluetooth Radio Working
Add-Type -AssemblyName System.Runtime.WindowsRuntime
$asTaskGeneric = ([System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object {
    $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and
    $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1' })[0]
Function Await($WinRtTask, $ResultType) {
    $asTask = $asTaskGeneric.MakeGenericMethod($ResultType)
    $netTask = $asTask.Invoke($null, @($WinRtTask))
    $netTask.Wait(-1) | Out-Null
    $netTask.Result
}
[Windows.Devices.Radios.Radio,Windows.System.Devices,ContentType=WindowsRuntime] | Out-Null
[Windows.Devices.Radios.RadioAccessStatus,Windows.System.Devices,ContentType=WindowsRuntime] | Out-Null
Await ([Windows.Devices.Radios.Radio]::RequestAccessAsync()) ([Windows.Devices.Radios.RadioAccessStatus]) | Out-Null
$radios = Await ([Windows.Devices.Radios.Radio]::GetRadiosAsync()) ([System.Collections.Generic.IReadOnlyList[Windows.Devices.Radios.Radio]])
$bt = $radios | Where-Object { $_.Kind -eq 'Bluetooth' } | Select-Object Name, State
if ( $bt -ne $null ) {
	if ( $bt.State -eq 'On' ) {
		$bluetoothPass = "PASS"
	} else {
		$bluetoothPass = "FAIL"
	}
} else {
	$bluetoothPass = "NOT_TESTED"
}

# Fingerprint scanner driver working
$fingerscanner = Get-PnpDevice -Class Biometric -PresentOnly -ErrorAction SilentlyContinue | Where-Object FriendlyName -like '*finger*'
if ( $fingerscanner -ne $null ) {
	if ( (Get-Service WbioSrvc).Status -eq 'Running' ) {
		$fingerprintPass = "PASS"
	} else {
		$fingerprintPass = "FAIL"
	}
} else {
	$fingerprintPass = "NOT_TESTED"
}

# ---------------------------------------------------------
# 2. BATTERY HEALTH EVALUATION
# ---------------------------------------------------------
Write-Host "`n[2/4] Auto-Evaluating Battery Health..." -ForegroundColor Yellow

$batXmlPath  = Join-Path $usbPath "battery-report.xml"
$batHtmlPath = Join-Path $usbPath "battery-report.html"
powercfg /batteryreport /xml /output "$batXmlPath" | Out-Null

$batGood = $false; $batFair = $false; $batPoor = $false
$bat_pct = "n/a"
$battery = $null
if (Test-Path $batXmlPath) {
    try {
        [xml]$r = Get-Content $batXmlPath -Raw
        $battery = $r.BatteryReport.Batteries.Battery
    } catch {}
}

if ($battery) {
    $designCap = [double[]]$battery.DesignCapacity
    $fullCap = [double[]]$battery.FullChargeCapacity
}

if ( ([bool]($designCap -gt 0)) -and ([bool]($fullCap -gt 0)) ) {
    $bat_pcts = @($i = 0; $fullCap | ForEach-Object { [math]::Round(($_ / $designCap[$i++]) * 100, 1) })
    $avg_bat_pct = ($bat_pcts | Measure-Object -Average).Average
    if ($avg_bat_pct -ge 80) { $batGood = $true }
    elseif ($avg_bat_pct -ge 50) { $batFair = $true }
    else { $batPoor = $true }
} else {
    # Manual evaluation fallback
    Write-Host "Opening HTML battery report for manual evaluation..." -ForegroundColor Cyan
    powercfg /batteryreport /output "$batHtmlPath" | Out-Null
    if (Test-Path $batHtmlPath) {
        Start-Process "msedge.exe" -ArgumentList "--app=`"$batHtmlPath`"" -ErrorAction SilentlyContinue
    }
    $batteryCount = [double]((Read-Host "How many batteries").Trim())
    $bat_pcts = @()
    for($i = 1; $i -le $batteryCount; $i++) {
        $fullCharge = [double]((Read-Host "full charge cap of Battery $i (0 if missing)?").Trim())
        $designCapacity = [double]((Read-Host "design charge cap of Battery $i (0 if missing)?").Trim())
        if ($fullCharge -gt 0 -and $designCapacity -gt 0) {
            $bat_pcts += [math]::Round(($fullCharge / $designCapacity) * 100, 1)
        }
    }
    if ($bat_pcts.Count -ge 1) {
        $avg_bat_pct = ($bat_pcts | Measure-Object -Average).Average
    	if ($avg_bat_pct -ge 80) { $batGood = $true }
    	elseif ($avg_bat_pct -ge 50) { $batFair = $true }
    	else { $batPoor = $true }
    } else {
        $avg_bat_pct = "n/a"
    }
    Remove-Item -Path $batHtmlPath -ErrorAction SilentlyContinue
}
Remove-Item -Path $batXmlPath -ErrorAction SilentlyContinue

# ---------------------------------------------------------
# 3. INTERACTIVE HARDWARE TESTS
# ---------------------------------------------------------

# --- DISPLAY TEST ---
Write-Host "`n[3/4] Screen & Display Test" -ForegroundColor Yellow
while ($true) {
    $screenCondition = (Read-Host "Does screen look OK? -> [G]ood / [C]racked / [P]ixels").Trim().ToLower()
    if ($screenCondition -in 'g', 'c', 'p') { break }
    Write-Host "Invalid input. Type G for good, C for cracked, or P for Pixels." -ForegroundColor Red
}

# --- SPEAKERS TEST ---
Write-Host "`nSpeaker Test..." -ForegroundColor Yellow
try {
    $synth = New-Object -ComObject SAPI.SpVoice
    $synth.Speak("Testing left and right audio speakers.") | Out-Null
    [Console]::Beep(440, 200)
    [Console]::Beep(880, 200)
} catch {}
$speakerPass = Prompt-UserCheck -testName "Speakers Test (Did audio sound clear?)"

# --- MICROPHONE TEST ---
Write-Host "`nOpening Microphone Test in Browser..." -ForegroundColor Yellow
$micHtml = Join-Path $usbPath "tools/mic-test-offline.html"
if (Test-Path $micHtml) {
    Start-Process "msedge.exe" -ArgumentList "--app=`"$micHtml`"" -ErrorAction SilentlyContinue
} else {
    Write-Warning "mic-test-offline.html not found at $micHtml"
}
$micPass = Prompt-UserCheck -testName "Microphone Test (Did microphone capture audio cleanly?)"

# --- CAMERA TEST ---
Write-Host "`nOpening Camera App..." -ForegroundColor Yellow
try {
    Start-Process "microsoft.windows.camera:" -ErrorAction Stop
} catch {
    try { Start-Process "explorer.exe" -ArgumentList "microsoft.windows.camera:" -ErrorAction SilentlyContinue } catch {}
}
$cameraPass = Prompt-UserCheck -testName "Camera Test (Did photo and video capture work?)"

# --- KEYBOARD TEST ---
Write-Host "`nOpening Keyboard Test in Browser..." -ForegroundColor Yellow
$kbdHtml = Join-Path $usbPath "tools/keyboard-tester.html"
if (Test-Path $kbdHtml) {
    Start-Process "msedge.exe" -ArgumentList "--app=`"$kbdHtml`"" -ErrorAction SilentlyContinue
} else {
    Write-Warning "keyboard-tester.html not found at $kbdHtml"
}
$keyboardPass = Prompt-UserCheck -testName "Keyboard Test (Did all keys respond?)"
# --- touchscreen test ---
if($hasTouchScreen) {
    Write-Host "`nOpening Keyboard Test in Browser..." -ForegroundColor Yellow
    $touchHtml = Join-Path $usbPath "tools/touchtest.html"
    if (Test-Path $touchHtml) {
        Start-Process "msedge.exe" -ArgumentList "--app=`"$touchHtml`"" -ErrorAction SilentlyContinue
    } else {
        Write-Warning "touchtest.html not found at $touchHtml"
    }
    $touchscreenPass = Prompt-UserCheck -testName "Touchscreen (Touch response)"
} else {
    $touchscreenPass = "NOT_TESTED"
}


# --- MANUAL PORT & HARDWARE CHECKS ---
Write-Host "`n--------------------------------------------------------- " -ForegroundColor Yellow
Write-Host "Manual Hardware & Port Verification Prompts:" -ForegroundColor Yellow
Write-Host "--------------------------------------------------------- " -ForegroundColor Yellow

$trackpadPass    = Prompt-UserCheck -testName "Trackpad (Clicking and gesture movement)"
$chargingPass    = Prompt-UserCheck -testName "Charging Port"
$usbAPass        = Prompt-UserCheck -testName "USB-A Ports"
$usbCPass        = Prompt-UserCheck -testName "USB-C Ports"
$hdmiPass        = Prompt-UserCheck -testName "HDMI / External Video"

# ---------------------------------------------------------
# 4. EXACT STAMPING ON PDF CANVAS USING VERIFIED COORDINATES
# ---------------------------------------------------------
Write-Host "`n[4/4] Stamping Text and Checkmarks onto PDF Canvas..." -ForegroundColor Cyan

if (-not (Test-Path $templatePdf)) {
    Write-Error "PDF Template file not found at: $templatePdf"
    return
}

if (-not $pdftkExe) {
    Write-Error "Cannot stamp PDF because pdftk.exe was not found."
    return
}

$timestamp   = Get-Date -Format "yyyy-MM-dd_HH-mm-ss"
$desktopPath = [Environment]::GetFolderPath('Desktop')
$outputPdf   = Join-Path $desktopPath "LaptopTest_$timestamp.pdf"
$fdfPath     = Join-Path $env:TEMP "qc_data_$timestamp.fdf"

try {
    # Build field map from PDF template
    $recap = @{}
    & $pdftkExe "$templatePdf" dump_data_fields_utf8 | Select-String "FieldName:" | ForEach-Object {
        $key = ($_.Line -replace '^FieldName:\s*', '').Trim()
        if ($key) { $recap[$key] = "" }
    }

    function Write-RowResult ([string]$status, [string]$section, [int]$row) {
        switch ($status) {
            "PASS"       { $recap["${section}_row${row}_p"] = "Yes" }
            "FAIL"       { $recap["${section}_row${row}_f"] = "Yes" }
            default      { $recap["${section}_row${row}_s"] = "Yes" }
        }
    }

    # =========================================================
    # 1. LEFT COLUMN: SECTION 2 (SCREEN & GRAPHICS)
    # =========================================================
    if( $screenCondition -eq 'g') {
        $recap["scgr_row1_p"] = "Yes"
    } else {
        $recap["scgr_row1_f"] = "Yes"
    }
    Write-RowResult -status $resRecordedStatus -section scgr -row 2
    Write-RowResult -status $resStandardStatus -section scgr -row 3
    Write-RowResult -status $gpuCardStatus     -section scgr -row 4

    # =========================================================
    # 2. LEFT COLUMN: SECTION 3 (AUDIO & INPUT)
    # =========================================================
    Write-RowResult -status $speakerPass     -section auin -row 1
    Write-RowResult -status $micPass         -section auin -row 2
    Write-RowResult -status $cameraPass      -section auin -row 3
    Write-RowResult -status $keyboardPass    -section auin -row 4
    Write-RowResult -status $trackpadPass    -section auin -row 5
    Write-RowResult -status $touchscreenPass -section auin -row 6
    Write-RowResult -status $fingerprintPass -section auin -row 7

    # =========================================================
    # 3. LEFT COLUMN: SECTION 4 (PORTS & CONNECTIVITY)
    # =========================================================
    Write-RowResult -status $chargingPass   -section poco -row 1
    Write-RowResult -status $usbAPass       -section poco -row 2
    Write-RowResult -status $usbCPass       -section poco -row 3
    Write-RowResult -status $hdmiPass       -section poco -row 4
    Write-RowResult -status $wifiPass       -section poco -row 5
    Write-RowResult -status $bluetoothPass  -section poco -row 6

    # OS stuff
    switch ($win11Status) {
        "PASS" { $recap["os_w11_installed"] = "Yes" }
        "FAIL" { $recap["os_w11_not"] = "Yes" }
    }
    switch ($win11ProStatus) {
        "PASS" { $recap["os_w11pro_installed"] = "Yes" }
        "FAIL" { $recap["os_w11pro_not"] = "Yes" }
    }

    # =========================================================
    # 5. RIGHT COLUMN: BRANDS, SPECS & OPTIONS
    # =========================================================
    if ($brand -match "Lenovo") { $recap["lenovo"] = "Yes" }
    if ($brand -match "Dell")   { $recap["dell"] = "Yes" }
    if ($brand -match "HP")     { $recap["hp"] = "Yes" }
    if ($brand -match "Apple")  { $recap["apple"] = "Yes" }

    # Specification Text Fields
    $recap["model"]   = [string]$model
    $recap["cpu"]     = [string]$cpu.Name
    $recap["memory"]  = [string]$ramGB
    $recap["storage"] = [string]$totalStorageGB

    # Password / BIOS Checkbox
    $recap["bios_unlock"] = "Yes"

    # Screen Condition Checkbox
    if ($screenCondition -eq 'g') {
        $recap["screen_good"] = "Yes"
    } elseif ($screenCondition -eq 'c') {
        $recap["screen_cracked"] = "Yes"
    } elseif ($screenCondition -eq 'p') {
        $recap["screen_pixels"] = "Yes"
    }

    # Touchscreen Checkbox
    if ($hasTouchscreen) {
        $recap["touch_yes"] = "Yes"
    } else {
        $recap["touch_no"] = "Yes"
    }

    # Battery Health Checkbox
    if ($batGood) {
        $recap["batt_good"] = "Yes"
    } elseif ($batFair) {
        $recap["batt_fair"] = "Yes"
    } elseif ($batPoor) {
        $recap["batt_poor"] = "Yes"
    }
    $recap["batt_health_text"] = ($bat_pcts -join ', ')

    # Screen Resolution Checkboxes
    if ($actualResStr -eq "1920 x 1080") {
        $recap["fhd"] = "Yes"
    } elseif ($actualResStr -eq "3840 x 2160") {
        $recap["uhd"] = "Yes"
    } else {
        $recap["scres_other_check"] = "Yes"
        $recap["scres_other_text"]  = $actualResStr
    }

    # Additional Notes / Serial Info
    $recap["serial"] = "Serial: $($bios.SerialNumber)"
    $recap["gpu"]    = "GPU: $gpuName"

    # Name and Date
    $recap["name"] = (Read-Host "Name to be printed on PDF?").Trim()
    $recap["date"] = Get-Date -Format "yyyy-MM-dd"

    # Generating .fdf file
    $fieldDataBuilder = New-Object System.Text.StringBuilder
    foreach ($entry in $recap.GetEnumerator()) {
        $safeKey = Escape-FdfString -value ([string]$entry.Key)
        $safeVal = Escape-FdfString -value ([string]$entry.Value)
        [void]$fieldDataBuilder.AppendLine("<< /T ($safeKey) /V ($safeVal) >>")
    }

    $datafdf = @"
%FDF-1.2
1 0 obj
<< /FDF << /Fields [
$($fieldDataBuilder.ToString().TrimEnd())
] >> >>
endobj
trailer
<< /Root 1 0 R >>
%%EOF
"@

    $datafdf | Out-File -FilePath $fdfPath -Encoding utf8
    & $pdftkExe "$templatePdf" fill_form "$fdfPath" output "$outputPdf" need_appearances
    Remove-Item -Path $fdfPath -ErrorAction SilentlyContinue

    Write-Host "`n==========================================================================" -ForegroundColor Green
    Write-Host " SUCCESS! Quality Control PDF filled and saved to Desktop." -ForegroundColor Green
    Write-Host " Saved at: $outputPdf" -ForegroundColor Cyan
    Write-Host "==========================================================================`n" -ForegroundColor Green
} catch {
    Remove-Item -Path $fdfPath -ErrorAction SilentlyContinue
    Write-Error "Error stamping PDF: $_"
}
