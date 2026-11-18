# C07-LAB02 answers. Replace each 'return $null' with a PIPELINE that answers the question.
# Rules: use pipelines (Get-ChildItem, Import-Csv, Where-Object, Sort-Object, Group-Object, Measure-Object,
# Select-Object ...) and return objects, not formatted text. Never use Format-Table, Write-Host or Out-String here.
# $Data is the data folder (it contains logs\<service>\*.log and inventory.csv).

function Get-Q1 { param([string]$Data)
    # The three largest .log files under logs\ (all services), largest first. Return the file objects.
    return $null
}
function Get-Q2 { param([string]$Data)
    # How many .log files does each service folder hold? Return a hashtable: service name -> count.
    return $null
}
function Get-Q3 { param([string]$Data)
    # Total size of all .log files in kilobytes (1 KB = 1024 bytes), rounded to 1 decimal. Return a number.
    return $null
}
function Get-Q4 { param([string]$Data)
    # Names of inventory items with fewer than 10 in stock (Qty), sorted by Name. Return an array of strings.
    return $null
}
function Get-Q5 { param([string]$Data)
    # The Category with the highest total stock value (sum of Qty * UnitPrice). Return its name.
    return $null
}
function Get-Q6 { param([string]$Data)
    # Average UnitPrice per Category, rounded to 2 decimals. Return a hashtable: category -> average.
    return $null
}
function Get-Q7 { param([string]$Data)
    # The distinct service folder names under logs\, sorted. Return an array of strings.
    return $null
}
function Get-Q8 { param([string]$Data)
    # The name of the process that uses the most memory (working set) right now. Return the name.
    return $null
}
function Get-Q9 { param([string]$Data)
    # How many different process names are running right now? Return a number.
    return $null
}
function Get-Q10 { param([string]$Data)
    # The names of the three environment variables with the longest VALUES, longest first. Return an array of strings.
    return $null
}
