<#
.SYNOPSIS
  Create destination-tenant users from a CSV and assign a licence (Microsoft Graph PowerShell).
  Users get the onmicrosoft.com UPN until cutover; the custom domain is added at cutover.

.DESCRIPTION
  CSV columns: DisplayName,GivenName,Surname,MailNickname,UsageLocation,SkuPartNumber
  Initial passwords are written to a CSV you must move to the password vault and delete.

.EXAMPLE
  Connect-MgGraph -Scopes 'User.ReadWrite.All','Organization.Read.All'
  .\New-DestinationUsers.ps1 -Csv .\users.csv -TenantDomain contoso2.onmicrosoft.com -WhatIf
#>
[CmdletBinding(SupportsShouldProcess)]
param(
    [Parameter(Mandatory)] [string] $Csv,
    [Parameter(Mandatory)] [string] $TenantDomain,
    [string] $PasswordOut = '.\initial-passwords.csv'
)

function New-RandomPassword {
    $chars = 'ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz23456789!@#%*?'
    -join (1..16 | ForEach-Object { $chars[(Get-Random -Maximum $chars.Length)] })
}

$skus = Get-MgSubscribedSku
$out  = [System.Collections.Generic.List[object]]::new()

foreach ($u in (Import-Csv $Csv)) {
    $upn = "$($u.MailNickname)@$TenantDomain"
    if (Get-MgUser -Filter "userPrincipalName eq '$upn'" -ErrorAction SilentlyContinue) { Write-Warning "$upn exists"; continue }
    $pw = New-RandomPassword
    $params = @{
        DisplayName       = $u.DisplayName
        GivenName         = $u.GivenName
        Surname           = $u.Surname
        MailNickname      = $u.MailNickname
        UserPrincipalName = $upn
        UsageLocation     = $u.UsageLocation
        AccountEnabled    = $true
        PasswordProfile   = @{ Password = $pw; ForceChangePasswordNextSignIn = $true }
    }
    if (-not $PSCmdlet.ShouldProcess($upn, 'Create user + licence')) { continue }
    $new = New-MgUser @params

    $sku = $skus | Where-Object SkuPartNumber -eq $u.SkuPartNumber
    if ($sku) {
        Set-MgUserLicense -UserId $new.Id -AddLicenses @(@{ SkuId = $sku.SkuId }) -RemoveLicenses @() | Out-Null
    } else { Write-Warning "$upn - SKU $($u.SkuPartNumber) not found in tenant" }

    $out.Add([pscustomobject]@{ UserPrincipalName = $upn; InitialPassword = $pw })
    Write-Host "Created $upn" -ForegroundColor Green
}
if ($out.Count) {
    $out | Export-Csv $PasswordOut -NoTypeInformation
    Write-Warning "Initial passwords written to $PasswordOut. Move them to the vault and delete the file."
}
