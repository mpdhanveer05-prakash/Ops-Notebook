# STARTER (works interactively only): cancels PENDING orders older than MaxAgeMinutes.
# Turn it into a safe unattended job (see the lesson's practical assignment).
param(
    [Parameter(Mandatory)][string]$OrdersFile,
    [Parameter(Mandatory)][string]$CancelLog,
    [int]$MaxAgeMinutes = 30
)
$orders = Get-Content $OrdersFile -Raw | ConvertFrom-Json
$now = Get-Date
foreach ($o in $orders) {
    if ($o.status -eq 'PENDING' -and ($now - [datetime]$o.created_at).TotalMinutes -ge $MaxAgeMinutes) {
        Write-Host "Cancelling order $($o.id)"
        Add-Content -Path $CancelLog -Value "$($o.id),$now"
    }
}
