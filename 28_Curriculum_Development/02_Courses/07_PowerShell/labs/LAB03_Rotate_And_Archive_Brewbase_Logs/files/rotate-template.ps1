# C07-LAB03 rotate.ps1 (starter). Archive .json logs older than N days into dated zip files,
# delete each original ONLY after the archive is verified, and write report.json.
# Complete every TODO. Keep the parameters exactly as they are: check.ps1 calls them.
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$LogPath,
    [Parameter(Mandatory)][string]$ArchivePath,
    [int]$OlderThanDays = 7,
    [switch]$WhatIf
)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.IO.Compression.FileSystem   # lets Windows PowerShell 5.1 read zip files

# TODO 1: compute the cutoff date (now minus $OlderThanDays) and list the *.json files (files only, not README.txt)
#         in $LogPath whose LastWriteTime is older than the cutoff.

# TODO 2: if nothing is old enough, print 'Nothing to rotate.' and return (running twice must be harmless).

# TODO 3: create $ArchivePath if it does not exist.

# TODO 4: group the old files by the DATE of their LastWriteTime (yyyy-MM-dd). For each group:
#         a) archive path = brewbase-logs-<date>.zip inside $ArchivePath
#         b) Compress-Archive the group's files into it, passing -WhatIf:$WhatIf
#         c) when NOT in -WhatIf mode: open the zip (System.IO.Compression.ZipFile.OpenRead), confirm every
#            file name is present with the same Length; only then Remove-Item the originals.
#            If verification fails, keep the originals and write an error.

# TODO 5: when NOT in -WhatIf mode, write report.json in $ArchivePath with these fields:
#         FilesArchived, ArchiveCount, BytesOriginal, BytesArchived (sum of the zip file sizes), BytesSaved, Cutoff
