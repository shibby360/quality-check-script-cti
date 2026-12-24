# How it works
## updater.bat
- compare hashes of necessary files currently on disk with remote Github repo
- update files if necessary, download files if not found locally
- can't delete old files(like the `tools/xxhsum.exe`)
## activation.bat
only start this when ALL windows updates have completed
- first checks if updater file is up to date
- if not, it updates the updater file and asks you to rerun the updater because it messes with the processes and file writing issues if activation tries to restart it
- then opens `LaptopTest.ps1` to run in an elevated session
## LaptopTest
### starting/spec evaluation
- creates an initial filelist of `C:\Windows\System32` and `C:\Users` (on USB drive)
- queries `Get-CimInstance` for:
  - RAM
  - Storage calculation, excludes USB drives(might look weird because of GB/GiB mismatches)
  - GPU information and display resolution
  - OS detection
- to check if touchscreen actually exists, uses `Get-PnpDevice`
### wifi:
- checks `Get-NetAdapter` to see if adapter is healthy, 
- then does `Test-NetConnection` to `8.8.8.8` to check for internet connection
### bluetooth:
- checks all radios to find bluetooth
- if it doesnt find a bluetooth radio, bluetooth is marked as "not tested"/"skipped"
- if it finds a radio
  - radio state is up: "pass"
  - radio state is down: "fail"
### fingerprint:
- checks `Get-PnpDevice` to see if drivers exist, if drivers don't exist then marked as "not tested"/"skipped"
- checks if `WbioSrvc`(Windows Biometric Service) is running, then "pass" or "fail" accordingly
### battery
- uses `powercfg.exe` and reads "Design Capacity" and "Full Charge capacity"
  - if it was unable to read, it will show HTML file and ask user to input
- does full charge capacity divided by design capacity for each battery
- checkbox is filled using the average battery healths:
  - above 80% is good
  - 50-79% is fair
  - below 49% is poor
- text box is filled with comma-seperated list of every battery health, in order it was shown by `powercfg.exe`
### interactive hardware tests
for all of these user is asked whether to pass/fail/skip
- asks if screen looks aight, should be obvious whether or not screen is fine
- speaker test, make sure volume is up
- mic text, allow mic access and make some noise lowkey
- for camera make sure you can see video/photo, not necessary to take any photos/video
  - for the permissions allow camera/settings to access camera(usually first two), but don't allow windows to access location, etc.(usually last one)
- keyboard test, make sure to get all keys. test all the keys on the physical keyboard, don't worry about keys that show up in the HTML page but are not on your working physical keyboard
  - make sure to fail if the keyboard on the computer is not working and external keyboard is required
- touchscreen test, touch the window and make sure the X's show up in the right spots to make sure it is registering touches
### manual port/hardware checks
- self explanatory, make sure all the ports and trackpad work properly
- make sure to fail trackpad if external mouse is required
- make sure to put "not tested"/"skip" on ports that don't exist on the device, such as USBC or HDMI
### pdf stamping
- fills out PDF form with `tools/pdftk.exe`(does not use coordinates, uses checkboxes and text fields placed with LibreOffice and such)
- saves it to user desktop(usually in OOBE context, it is `defaultuser0`)
- `cleanup.bat`(should be run at very end) takes care of deleting PDF
## cleanup.bat
this is intended to be run right before putting it in done pile, it deletes the PDF and CTI wifi
- builds a new/final filelist of `C:\Windows\System32` and `C:\Users` (on USB drive)
- compares it with the original, asks to delete any files found in the new list that were not in the old list(includes generated PDF)
- clears out recycle bin
- deletes CTI wifi
- deletes both filelists