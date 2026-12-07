<#
.SYNOPSIS
  Summarise the Microsoft 365 admin center "OneDrive usage" CSV export for migration sizing.

.DESCRIPTION
  - Converts bytes to binary GB (1024^3) so numbers match the admin center.
  - Flags deleted accounts and accounts with no / old activity as exclusion candidates.
  - Outputs a sorted table and an optional CSV.

.EXAMPLE
  .\Get-OneDriveUsageSummary.ps1 -Path .\OneDriveUsageAccountDetail.csv -StaleDays 90 -OutCsv .\onedrive-sizing.csv
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)] [string] $Path,
    [int] $StaleDays = 90,
    [string] $OutCsv
)

$rows  = Import-Csv -Path $Path
$today = Get-Date

$result = foreach ($r in $rows) {
    $bytes = [double]($r.'Storage Used (Byte)' -as [double])
    $gb    = [math]::Round($bytes / [math]::Pow(1024, 3), 2)

    $last = $null
    if ($r.'Last Activity Date') { $last = [datetime]$r.'Last Activity Date' }

    $flag = @()
    if ($r.'Is Deleted' -eq 'True')                       { $flag += 'Deleted' }
    if (-not $last)                                       { $flag += 'NoActivity' }
    elseif (($today - $last).TotalDays -gt $StaleDays)    { $flag += "Stale>$StaleDays d" }
    if ($gb -eq 0)                                        { $flag += 'Empty' }

    [pscustomobject]@{
        Owner        = $r.'Owner Principal Name'
        StorageGB    = $gb
        Files        = $r.'File Count'
        LastActivity = if ($last) { $last.ToString('yyyy-MM-dd') } else { '' }
        Review       = ($flag -join ', ')
    }
}

$result = $result | Sort-Object StorageGB -Descending
$total  = ($result | Measure-Object StorageGB -Sum).Sum

$result | Format-Table -AutoSize
"`nTotal OneDrive: {0:N2} GB across {1} accounts" -f $total, $result.Count
"Accounts flagged for review: {0}" -f ($result | Where-Object Review).Count

if ($OutCsv) { $result | Export-Csv -Path $OutCsv -NoTypeInformation; "Saved: $OutCsv" }
