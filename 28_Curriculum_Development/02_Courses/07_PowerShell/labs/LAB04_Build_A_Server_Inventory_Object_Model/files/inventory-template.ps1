# C07-LAB04 inventory.ps1 (starter). Turn the text dump servers.txt into typed objects.
# Dot-source this file (. .\inventory.ps1) and call:  $inv = Import-ServerInventory -Path .\servers.txt
#
# Rules for one data line: five fields separated by | (trim each field):
#   name | address | version | commissioned | role
#   - blank lines and lines that start with # are ignored
#   - address  : a FULL IPv4 address (exactly four dotted parts) or an IPv6 address; typed [ipaddress].
#                Careful: [ipaddress]'10.1' is accepted by .NET as 10.0.0.1, so test the number of parts yourself.
#   - version  : typed [version]; at least major.minor ('7.x' and '7' are invalid)
#   - commissioned : typed [datetime], exact format yyyy-MM-dd ('2026-02-30' is invalid)
#   - role     : one of web, api, db, cache, queue, worker, build, monitor, edge (use the -in operator)
# A line with a wrong field count, or any bad field, goes to Invalid with ALL its problems in Reason.
# Use these words in Reason so the checker can find them: fields, address, version, commissioned, role.
#
# Return ONE [pscustomobject] with three properties:
#   Servers : array of [pscustomobject] (Name [string], Address [ipaddress], Version [version],
#             Commissioned [datetime], Role [string]), sorted by Commissioned (oldest first) then Name
#   Invalid : array of [pscustomobject] (LineNumber [int], Name [string or $null], Line [string], Reason [string])
#   Index   : an [ordered] dictionary name -> server object, in the same order as Servers
#
# Style rules checked by check.ps1: use [pscustomobject] and [ordered]; do not use += to grow an array
# (collect into a [System.Collections.Generic.List[object]] or assign the output of a foreach).

function Import-ServerInventory {
    param([Parameter(Mandatory)][string]$Path)
    # TODO 1: read the file, skip blank and comment lines, split each data line on |
    # TODO 2: validate every field with TryParse (never with try/catch around a cast) and collect ALL problems
    # TODO 3: build the typed objects, sort them, build the ordered index
    # TODO 4: return the single result object
}
