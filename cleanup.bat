@echo off
:: cleanup
:: don't make any changes after running this, do this after all of the checks
:: this is really only designed to run after you use activation.bat/LaptopTest.ps1, otherwise you need to do manual cleanup/reset
powershell -NoProfile -Command "$s = (Get-Content -LiteralPath '%~f0' -Raw) -split ':PS1\r?\n', 2; Invoke-Expression $s[1]"
exit /b

:PS1
$scriptRoot = (Get-Location).Path
Get-ChildItem -Path "C:\Windows\System32", "C:\Users\Upadhs1\Documents\tex" -Recurse -ErrorAction SilentlyContinue |
  Select-Object -ExpandProperty FullName |
  Out-File -FilePath (Join-Path $scriptRoot "final_file_scan.txt") -Encoding utf8
Compare-Object (Get-Content (Join-Path $scriptRoot "initial_file_scan.txt")) (Get-Content ((Join-Path $scriptRoot "final_file_scan.txt"))) | Where-Object SideIndicator -eq '=>' | ForEach-Object {
	$name = $_.InputObject
	do {
		$deletebool = Read-Host "Delete ${name}? (y/n)"
	} while ( $deletebool -notmatch '^[yn]$' )
	if ( $deletebool -eq 'y' ) {
		Write-Host "Deleting $name"
		Remove-Item $name
	} else {
		Write-Host "Skipping $name"
	}
}

Remove-Item (Join-Path $scriptRoot "initial_file_scan.txt")
Remove-Item (Join-Path $scriptRoot "final_file_scan.txt")
Clear-RecycleBin -ErrorAction SilentlyContinue
netsh wlan delete profile name="CTI"