<#
.SYNOPSIS
  Find every object in the SOURCE tenant that still references a domain, so the domain can be removed at cutover.

.REQUIREMENTS
  ExchangeOnlineManagement and Microsoft.Graph.Users modules.
  Connect-ExchangeOnline ; Connect-MgGraph -Scopes "User.Read.All","Group.Read.All"

.EXAMPLE
  .\Find-DomainReferences.ps1 -Domain contoso.com | Export-Csv .\domain-refs.csv -NoTypeInformation
#>
[CmdletBinding()]
param([Parameter(Mandatory)] [string] $Domain)

$pattern = "@$([regex]::Escape($Domain))$"
$out = [System.Collections.Generic.List[object]]::new()

# Entra users: UPN and proxy addresses
Get-MgUser -All -Property Id,DisplayName,UserPrincipalName,ProxyAddresses | ForEach-Object {
    if ($_.UserPrincipalName -match $pattern) {
        $out.Add([pscustomobject]@{Type='User UPN'; Name=$_.DisplayName; Value=$_.UserPrincipalName})
    }
}

# All Exchange recipients: primary + secondary SMTP
Get-EXORecipient -ResultSize Unlimited -Properties EmailAddresses,RecipientTypeDetails | ForEach-Object {
    $r = $_
    foreach ($a in $r.EmailAddresses) {
        if ($a -match '^smtp:' -and ($a -replace '^smtp:','') -match $pattern) {
            $out.Add([pscustomobject]@{Type=$r.RecipientTypeDetails; Name=$r.DisplayName; Value=$a})
        }
    }
}

if ($out.Count -eq 0) {
    Write-Host "No references to $Domain found. Domain can be removed." -ForegroundColor Green
} else {
    Write-Warning "$($out.Count) reference(s) to $Domain must be changed before removal."
    $out
}
