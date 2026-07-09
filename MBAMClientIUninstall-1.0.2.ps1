
<#
.SUMMARY
  Uninstall the Microsoft MBAM Client Agent.

.DESCRIPTION
  Uninstall the Microsoft MBAM Client Agent.

.PARAMETERS
  MBAMClientUninstall-1.0.2.ps1
    -DisableMBAM = Can enable this switch for more control. By default it will disable MBAM client.

.NOTES/REFERENCES
  Current Version=1.0.2
  Date: 5.20.2026
  Author: Steve Molzahn

  Run as SYSTEM or elevated admin

  Changelog:
  5.20.2026
    - Initial script creation. v1.0.2

#>

# VARIABLES
$ErrorActionPreference = "SilentlyContinue"

function Get-TimeStamp {  
    return "[{0:MM/dd/yy} {0:HH:mm:ss}]" -f (Get-Date)  
}

# Log path
$LogPath = "C:\Windows\Logs\MBAM-Client-Uninstall.log"
$LogDir = Split-Path $LogPath
if (-not (Test-Path $LogDir)) {
    New-Item -ItemType Directory -Path $LogDir -Force | Out-Null
}

Start-Transcript -Path $LogPath -Append

Write-Output "$(Get-TimeStamp) Process started"

Write-Output "Searching for MBAM client installation..."

# Common MBAM product names
$mbamApps = Get-WmiObject -Class Win32_Product | Where-Object {
    $_.Name -like "*MBAM*" -or $_.Name -like "*Microsoft BitLocker Administration and Monitoring*"
}

if ($mbamApps) {
    foreach ($app in $mbamApps) {
        Write-Output "Uninstalling: $($app.Name)"
        $result = $app.Uninstall()

        if ($result.ReturnValue -eq 0) {
            Write-Output "Successfully uninstalled $($app.Name)"
        } else {
            Write-Output "Failed to uninstall $($app.Name). Return code: $($result.ReturnValue)"
        }
    }
}
else {
    Write-Output "No MBAM client found via Win32_Product. Trying registry uninstall method..."

    $paths = @(
        "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*",
        "HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*"
    )

    foreach ($path in $paths) {
        $apps = Get-ItemProperty $path | Where-Object {
            $_.DisplayName -like "*MBAM*" -or $_.DisplayName -like "*BitLocker Administration and Monitoring*"
        }

        foreach ($app in $apps) {
            Write-Output "Uninstalling: $($app.DisplayName)"

            if ($app.UninstallString) {
                # Clean up uninstall string if needed
                $cmd = $app.UninstallString.Replace("msiexec.exe","").Trim()

                Start-Process "msiexec.exe" -ArgumentList "$cmd /qn /norestart" -Wait

                Write-Output "Uninstall command executed for $($app.DisplayName)"
            }
        }
    }
}

Write-Output "MBAM uninstall process completed."

Stop-Transcript
