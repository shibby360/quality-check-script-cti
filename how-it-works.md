# How it works
## updater.bat
- compare hashes of necessary files currently on disk with remote Github repo
- update files if necessary, download files if not found locally
- can't delete old files(like the `tools/xxhsum.exe`)
## activation.bat
- first checks if updater file is up to date
- if not, it updates the updater file and asks you to rerun the updater because it messes with the processes and file writing issues if activation tries to restart it
- then opens `LaptopTest.ps1` to run in an elevated session
## LaptopTest
## cleanup.bat
this is intended to be run right before putting it in done pile, it deletes the PDF and CTI wifi
- builds a new filelist of `C:\Windows\System32` and `C:\Users` (on USB drive)
- compares it with the original, asks to delete any files found in the new list that were not in the old list(includes generated PDF)
- clears out recycle bin
- deletes CTI wifi
- deletes both filelists