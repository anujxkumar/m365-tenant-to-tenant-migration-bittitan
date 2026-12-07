<#
.SYNOPSIS
  Cutover helper for the SOURCE tenant: move every mailbox/group/contact off the custom domain to
  @<tenant>.onmicrosoft.com and set UPNs, so the domain can be removed. Writes an old->new map
  (needed to update MigrationWiz source addresses).

.NOTES
  Run Find-DomainReferences.ps1 first and after. Test with -WhatIf. Requires:
  Connect-ExchangeOnline ; Connect-MgGraph -Scopes 'User.ReadWrite.All'

.EXAMPLE
  .\Switch-SourceToOnMicrosoft.ps1 -Domain contoso.com -OnMicrosoft contoso.onmicrosoft.com -WhatIf
#>
[CmdletBinding(SupportsShouldProcess)]
param(
    [Parameter(Mandatory)] [string] $Domain,
    [Parameter(Mandatory)] [string] $OnMicrosoft,
    [string] $MapOut = '.\address-map.csv'
)
$pattern = "@$([regex]::Escape($Domain))$"
$map = [System.Collections.Generic.List[object]]::new()

# 1. Mailboxes (user, shared, room, equipment)
foreach ($m in Get-EXOMailbox -ResultSize Unlimited -Properties EmailAddresses) {
    $hits = $m.EmailAddresses | Where-Object { $_ -match '^smtp:' -and ($_ -replace '^smtp:','') -match $pattern }
    if (-not $hits) { continue }
    $newPrimary = "$($m.Alias)@$OnMicrosoft"
    if ($PSCmdlet.ShouldProcess($m.PrimarySmtpAddress, "Primary -> $newPrimary; remove $($hits.Count) $Domain address(es)")) {
        Set-Mailbox -Identity $m.Identity -WindowsEmailAddress $newPrimary
        Set-Mailbox -Identity $m.Identity -EmailAddresses @{ Remove = @($hits | ForEach-Object { $_ -replace '^SMTP:','smtp:' }) }
    }
    $map.Add([pscustomobject]@{ Type = $m.RecipientTypeDetails; Old = $m.PrimarySmtpAddress; New = $newPrimary })
}

# 2. Groups and distribution lists
foreach ($g in Get-Recipient -ResultSize Unlimited -RecipientTypeDetails GroupMailbox, MailUniversalDistributionGroup, MailUniversalSecurityGroup, DynamicDistributionGroup) {
    $hits = $g.EmailAddresses | Where-Object { $_ -match '^smtp:' -and ($_ -replace '^smtp:','') -match $pattern }
    if (-not $hits) { continue }
    $newPrimary = "$($g.Alias)@$OnMicrosoft"
    if ($PSCmdlet.ShouldProcess($g.PrimarySmtpAddress, "Group primary -> $newPrimary")) {
        switch ($g.RecipientTypeDetails) {
            'GroupMailbox'              { Set-UnifiedGroup -Identity $g.Identity -PrimarySmtpAddress $newPrimary; Set-UnifiedGroup -Identity $g.Identity -EmailAddresses @{ Remove = @($hits) } }
            'DynamicDistributionGroup'  { Set-DynamicDistributionGroup -Identity $g.Identity -PrimarySmtpAddress $newPrimary; Set-DynamicDistributionGroup -Identity $g.Identity -EmailAddresses @{ Remove = @($hits) } }
            default                     { Set-DistributionGroup -Identity $g.Identity -PrimarySmtpAddress $newPrimary; Set-DistributionGroup -Identity $g.Identity -EmailAddresses @{ Remove = @($hits) } }
        }
    }
    $map.Add([pscustomobject]@{ Type = $g.RecipientTypeDetails; Old = $g.PrimarySmtpAddress; New = $newPrimary })
}

# 3. UPNs
foreach ($u in Get-MgUser -All -Property Id,UserPrincipalName,MailNickname) {
    if ($u.UserPrincipalName -notmatch $pattern) { continue }
    $newUpn = "$($u.UserPrincipalName.Split('@')[0])@$OnMicrosoft"
    if ($PSCmdlet.ShouldProcess($u.UserPrincipalName, "UPN -> $newUpn")) { Update-MgUser -UserId $u.Id -UserPrincipalName $newUpn }
    $map.Add([pscustomobject]@{ Type = 'UPN'; Old = $u.UserPrincipalName; New = $newUpn })
}

$map | Export-Csv $MapOut -NoTypeInformation
"Wrote $($map.Count) entries to $MapOut. Update MigrationWiz source addresses from this file, then rerun Find-DomainReferences.ps1."
