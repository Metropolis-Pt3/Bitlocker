
<#
.SUMMARY
  Escrow Bitlocker Key to Entra / Intune

.DESCRIPTION
  Escrow OS Drive (System Drive) Bitlocker Key to Entra / Intune. If using the switch -DisableMBAM, this will stop the MBAM service and disable it.

.PARAMETERS
  EscrowBitlockerIntuneMBAM-2.0.2.ps1
    -DisableMBAM = Can enable this switch for more control. By default it will disable MBAM client.

.NOTES/REFERENCES
  Current Version=2.0.2
  Date: 6.4.2026
  Author: Steve Molzahn

  Changelog:
  6.4.2026
    - Initial script creation. v2.0.2

#>

<#
[CmdletBinding()]
param(
    [switch]$DisableMBAM
)
#>

# VARIABLES
$ErrorActionPreference = "SilentlyContinue"

function Get-TimeStamp {  
    return "[{0:MM/dd/yy} {0:HH:mm:ss}]" -f (Get-Date)  
}

# Log path
$LogPath = "C:\Windows\Logs\EscrowBitLockerIntuneMBAM.log"
$LogDir = Split-Path $LogPath
if (-not (Test-Path $LogDir)) {
    New-Item -ItemType Directory -Path $LogDir -Force | Out-Null
}

Start-Transcript -Path $LogPath -Append

Write-Output "$(Get-TimeStamp) Script started"

# ------------------------------------------------------------
# 1. CHECK HYBRID JOIN STATUS
# ------------------------------------------------------------
try {
    $dsreg = dsregcmd /status

    $AzureADJoined = ($dsreg | Select-String "AzureAdJoined").ToString().Split(":")[1].Trim()
    $DomainJoined  = ($dsreg | Select-String "DomainJoined").ToString().Split(":")[1].Trim()

    if ($AzureADJoined -ne "YES" -or $DomainJoined -ne "YES") {
        Write-Output "$(Get-TimeStamp) Device is NOT hybrid joined. AzureAdJoined=$AzureADJoined, DomainJoined=$DomainJoined. Exiting."
        Stop-Transcript
        exit 1
    }

    Write-Output "$(Get-TimeStamp) Device is hybrid Azure AD joined"
}
catch {
    Write-Output "$(Get-TimeStamp) Failed to determine hybrid join status. Exiting."
    Stop-Transcript
    exit 1
}

# ------------------------------------------------------------
# 2. CHECK MBAM CLIENT
# ------------------------------------------------------------
$MBAMService = Get-Service -Name "MBAMService" -ErrorAction SilentlyContinue

if (-not $MBAMService) {
    Write-Output "$(Get-TimeStamp) MBAM client service not found."
}

Write-Output "$(Get-TimeStamp) MBAM client detected"

# ------------------------------------------------------------
# 3. BITLOCKER OS DRIVE CHECK
# ------------------------------------------------------------
$mp  = $env:SystemDrive
$vol = Get-BitLockerVolume -MountPoint $mp

if ($vol.ProtectionStatus -ne "On") { 
    Write-Output "$(Get-TimeStamp) BitLocker protection is NOT ON for $mp. Exiting."
    Stop-Transcript
    exit 1
}

Write-Output "$(Get-TimeStamp) BitLocker protection is ON for $mp"

# ------------------------------------------------------------
# 4. ENSURE RECOVERY PASSWORD EXISTS
# ------------------------------------------------------------
$rp = $vol.KeyProtector | Where-Object { $_.KeyProtectorType -eq "RecoveryPassword" }

if (-not $rp) {
    Write-Output "$(Get-TimeStamp) No RecoveryPassword protector found. Creating one."
    Add-BitLockerKeyProtector -MountPoint $mp -RecoveryPasswordProtector | Out-Null

    $vol = Get-BitLockerVolume -MountPoint $mp
    $rp  = $vol.KeyProtector | Where-Object { $_.KeyProtectorType -eq "RecoveryPassword" }

    if (-not $rp) {
        Write-Output "$(Get-TimeStamp) Failed to create RecoveryPassword protector. Exiting."
        Stop-Transcript
        exit 1
    }
}

# ------------------------------------------------------------
# 5. ESCROW TO ENTRA (AAD)
# ------------------------------------------------------------
foreach ($kp in $rp) {
    try {
        BackupToAAD-BitLockerKeyProtector -MountPoint $mp -KeyProtectorId $kp.KeyProtectorId
        Write-Output "$(Get-TimeStamp) Escrowed key protector ID: $($kp.KeyProtectorId)"
    }
    catch {
        Write-Output "$(Get-TimeStamp) Failed to escrow key protector ID: $($kp.KeyProtectorId)"
    }
}

Write-Output "$(Get-TimeStamp) BitLocker key escrow process completed"

# ------------------------------------------------------------
# 6. DISABLE MBAM CLIENT (OPTIONAL / OR EXECUTE ALWAYS IF DESIRED)
# ------------------------------------------------------------
<#
if ($DisableMBAM -or $true) {   # <-- change to just ($DisableMBAM) if you want switch-controlled behavior
    try {
        if ($MBAMService.Status -ne "Stopped") { 
            Stop-Service -Name "MBAMService" -Force -ErrorAction SilentlyContinue 
        }
        Set-Service -Name "MBAMService" -StartupType Disabled -ErrorAction SilentlyContinue

        Write-Output "$(Get-TimeStamp) MBAM service stopped and disabled"
    }
    catch {
        Write-Output "$(Get-TimeStamp) Failed to stop/disable MBAM service"
    }
}
#>

Write-Output "$(Get-TimeStamp) Process completed successfully"

Stop-Transcript
