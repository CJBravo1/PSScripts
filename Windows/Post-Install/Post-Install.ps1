# Post-Install.ps1
# This script performs post-installation tasks

#####Windows Installation Functions#####
function Remove-WindowsBloat {
    Get-AppxPackage -AllUsers | Where-Object {
        $_.Name -notlike "*Store*" -and
        $_.Name -notlike "*Photos*" -and
        $_.Name -notlike "*Calculator*" -and
        $_.Name -notlike "*StickyNotes*" -and
        $_.Name -notlike "*Paint*" -and
        $_.Name -notlike "*SoundRecorder*" -and
        $_.Name -notlike "*WindowsTerminal*" -and
        $_.Name -notlike "*DesktopAppInstaller*"
    } | Remove-AppxPackage -ErrorAction SilentlyContinue
    
}
function Remove-SponsoredApps {
    # Stop Windows from silently installing promoted apps for this user
    $cdm = "HKCU:\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager"
    if (-not (Test-Path $cdm)) { New-Item -Path $cdm -Force | Out-Null }
    foreach ($name in "SilentInstalledAppsEnabled", "PreInstalledAppsEnabled", "OemPreInstalledAppsEnabled", "ContentDeliveryAllowed") {
        Set-ItemProperty -Path $cdm -Name $name -Value 0 -Type DWord
    }

    $patterns = @(
        "*Adobe*"
        "*WhatsApp*"
        "*Spotify*"
        "*Disney*"
        "*TikTok*"
        "*Instagram*"
        "*Facebook*"
        "*Netflix*"
        "*PrimeVideo*"
        "*CandyCrush*"
        "*LinkedIn*"
    )

    $provisioned = Get-AppxProvisionedPackage -Online
    foreach ($pattern in $patterns) {
        # Remove the provisioned copy so it is not installed for new users
        foreach ($package in ($provisioned | Where-Object { $_.DisplayName -like $pattern })) {
            Write-Host "Removing provisioned app $($package.DisplayName)" -ForegroundColor Green
            try {
                Remove-AppxProvisionedPackage -Online -PackageName $package.PackageName -ErrorAction Stop | Out-Null
            } catch {
                Write-Host "Could not remove $($package.DisplayName): $_" -ForegroundColor Yellow
            }
        }

        # Remove it for every existing user
        foreach ($package in (Get-AppxPackage -AllUsers -Name $pattern)) {
            Write-Host "Removing $($package.Name)" -ForegroundColor Green
            try {
                Remove-AppxPackage -Package $package.PackageFullName -AllUsers -ErrorAction Stop
            } catch {
                Write-Host "Could not remove $($package.Name): $_" -ForegroundColor Yellow
            }
        }
    }
}

function Install-WindowsUpdates 
{
    Write-Host "Checking for Windows Updates" -ForegroundColor Green
    Install-Module PSWindowsUpdate -Force -SkipPublisherCheck
    Import-Module PSWindowsUpdate
    Install-WindowsUpdate -AcceptAll
}

function Get-ActivationStatus {
    $activationStatus = (Get-CimInstance -Class SoftwareLicensingProduct -Filter "PartialProductKey IS NOT NULL AND LicenseStatus=1").LicenseStatus
    return $activationStatus
}

function Install-Winget {
        #Invoke-WebRequest -Uri "https://aka.ms/getwinget" -OutFile "Microsoft.DesktopAppInstaller_8wekyb3d8bbwe.msixbundle"
        #Reset Windows Store. 
        Write-Host "Resetting Windows Store" -ForegroundColor Green
        wsreset -i
        Start-Sleep -Seconds 60 -Verbose
        if ($null -eq (Get-ChildItem "C:\Program Files\WindowsApps" -Filter "*WindowsAppRuntime*"))
        {
            Write-Host "Installing Windows App Runtime" -ForegroundColor Green
            $exe = "$env:TEMP\war.exe"
            if ($false -eq (Test-Path $exe))
            {
                Invoke-WebRequest "https://aka.ms/windowsappsdk/1.8/1.8.260209005/windowsappruntimeinstall-x64.exe" -OutFile $exe
            }
            Start-Process $exe -Wait
        }
        $wingetPath = "https://aka.ms/getwinget"
        Add-AppxPackage -Path $wingetPath
    }

function Install-WingetApps 
{
    Write-Host "Checking for App Updates" -ForegroundColor Green
    winget upgrade --all --accept-package-agreements --accept-source-agreements

    Write-Host "Installing Apps" -ForegroundColor Green
    $apps = @(
        "Google.Chrome"
        "GitHub.cli"
        "Microsoft.OneDrive"
        "Microsoft.Powershell"
        "Microsoft.PowerToys"
        "Microsoft.VisualStudioCode"
        "Microsoft.WindowsTerminal"
    )

        foreach ($app in $apps) 
        {
            Write-Host "Installing $app" -ForegroundColor Green
            winget install --id $app  --accept-package-agreements --accept-source-agreements
        }
        # Set Google Chrome as the default browser
        $chromePath = "C:\Program Files\Google\Chrome\Application\chrome.exe"
        if (Test-Path $chromePath) {
            Start-Process $chromePath -ArgumentList "--make-default-browser" -NoNewWindow -Wait
            Write-Host "Google Chrome has been set as the default browser" -ForegroundColor Green
        } else {
            Write-Host "Google Chrome is not installed, cannot set as default browser" -ForegroundColor Red
        }
}

function Install-Office {
    $installOffice = Read-Host "Do you want to install an Office Suite? (y/n)"
    if ($installOffice -eq 'y') {
        $officeChoice = Read-Host "Which Office Suite do you want to install? (1) Microsoft Office (2) LibreOffice"
        switch ($officeChoice) {
            1 {
                Write-Host "Installing Microsoft Office Suite" -ForegroundColor Green
                Start-Job -ScriptBlock {winget install microsoft.office --accept-package-agreements --accept-source-agreements} -Name "Microsoft Office"
            }
            2 {
                Write-Host "Installing LibreOffice Suite" -ForegroundColor Green
                winget install --id TheDocumentFoundation.LibreOffice --accept-package-agreements --accept-source-agreements
            }
            default {
                Write-Host "Invalid choice. Skipping Office Suite installation" -ForegroundColor Yellow
            }
        }
    } else {
        Write-Host "Skipping Office Suite installation" -ForegroundColor Yellow
    }
}

function Install-Optionals {
    # Prompt to install WSL
    $installWSL = Read-Host "Do you want to install Windows Subsystem for Linux (WSL)? (y/n)"
    if ($installWSL -eq 'y') {
        Write-Host "Installing WSL" -ForegroundColor Green
        wsl --install
    } else {
        Write-Host "Skipping WSL installation" -ForegroundColor Yellow
    }

    $installSteam = Read-Host "Do you want to install Steam? (y/n)"
    if ($installSteam -eq 'y') {
        Write-Host "Installing Steam" -ForegroundColor Green
        winget install --id Valve.Steam --accept-package-agreements --accept-source-agreements
    } else {
        Write-Host "Skipping Steam installation" -ForegroundColor Yellow
    }
    
    # Prompt to install Docker Desktop
    $installDocker = Read-Host "Do you want to install Docker Desktop? (y/n)"
    if ($installDocker -eq 'y') {
        Write-Host "Installing Docker Desktop" -ForegroundColor Green
        winget install --id Docker.DockerDesktop --accept-package-agreements --accept-source-agreements
    } else {
        Write-Host "Skipping Docker Desktop installation" -ForegroundColor Yellow
    }

    # Prompt to install Tailscale
    $installTailscale = Read-Host "Do you want to install Tailscale? (y/n)"
    if ($installTailscale -eq 'y') {
        Write-Host "Installing Tailscale" -ForegroundColor Green
        winget install --id Tailscale.Tailscale --accept-package-agreements --accept-source-agreements
    } else {
        Write-Host "Skipping Tailscale installation" -ForegroundColor Yellow
    }

    # Prompt to install Windows Sandbox
    $installSandbox = Read-Host "Do you want to install Windows Sandbox? (y/n)"
    if ($installSandbox -eq 'y') {
        Write-Host "Installing Windows Sandbox" -ForegroundColor Green
        Enable-WindowsOptionalFeature -FeatureName "Containers-DisposableClientVM" -All -Online
    } else {
        Write-Host "Skipping Windows Sandbox installation" -ForegroundColor Yellow
    }

    # Prompt to install Hyper-V
    $installHyperV = Read-Host "Do you want to install Hyper-V? (y/n)"
    if ($installHyperV -eq 'y') {
        Write-Host "Installing Hyper-V" -ForegroundColor Green
        Enable-WindowsOptionalFeature -Online -FeatureName Microsoft-Hyper-V -All -NoRestart
    } else {
        Write-Host "Skipping Hyper-V installation" -ForegroundColor Yellow
    }
}

#####Windows Configuration Functions#####
function Set-UACSettings
{
    Set-ItemProperty -Path "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System" -Name "PromptOnSecureDesktop" -Value 0
}

function Test-WindowsActivation {
    <#
    .SYNOPSIS
    Checks whether Windows is activated and prints a concise result.
    .OUTPUTS
    [bool] - $true if activated, $false otherwise.
    #>
    try {
        $products = Get-CimInstance -ClassName SoftwareLicensingProduct -ErrorAction Stop
        $windowsProduct = $products | Where-Object { $_.Name -like "Windows*" -and $_.PartialProductKey } | Select-Object -First 1

        if (-not $windowsProduct) {
            Write-Host "Unable to find a Windows licensing product." -ForegroundColor Yellow
            return $false
        }

        switch ($windowsProduct.LicenseStatus) {
            1 {
                Write-Host "Windows is activated." -ForegroundColor Green
                return $true
            }
            0 {
                Write-Host "Windows is NOT activated." -ForegroundColor Red
                return $false
            }
            default {
                Write-Host "Windows activation status code: $($windowsProduct.LicenseStatus)" -ForegroundColor Yellow
                return $false
            }
        }
    } catch {
        Write-Host "Error checking activation status: $_" -ForegroundColor Red
        return $false
    }
}

function Activate-WindowsWithKey {
    <#
    .SYNOPSIS
    Installs a provided Windows product key and attempts online activation using the built-in slmgr.vbs tool.
    .PARAMETER ProductKey
    The 25-character product key (XXXXX-XXXXX-XXXXX-XXXXX-XXXXX).
    .EXAMPLE
    Activate-WindowsWithKey -ProductKey 'AAAAA-BBBBB-CCCCC-DDDDD-EEEEE'
    #>
    param(
        [Parameter(Mandatory=$true)]
        [string]$ProductKey=""
    )

    try {
        Write-Host "Installing product key..." -ForegroundColor Cyan
        cscript.exe "$env:windir\system32\slmgr.vbs" /ipk $ProductKey | Out-Null

        Write-Host "Attempting activation..." -ForegroundColor Cyan
        cscript.exe "$env:windir\system32\slmgr.vbs" /ato | Out-Null

        Start-Sleep -Seconds 5
        $activated = Test-WindowsActivation
        if ($activated) {
            Write-Host "Activation succeeded." -ForegroundColor Green
        } else {
            Write-Host "Activation may have failed. Check Settings -> Update & Security -> Activation or contact Microsoft support." -ForegroundColor Yellow
        }
    } catch {
        Write-Host "Error during activation: $_" -ForegroundColor Red
    }
}

function Disable-Telemetry {
    Write-Host "Disabling Windows Telemetry and Monitoring" -ForegroundColor Green

    # Disable telemetry services
    Get-Service -Name "DiagTrack", "dmwappushservice" | Stop-Service -Force
    Get-Service -Name "DiagTrack", "dmwappushservice" | Set-Service -StartupType Disabled

    # Disable telemetry tasks
    $tasks = @(
        "\Microsoft\Windows\Application Experience\Microsoft Compatibility Appraiser",
        "\Microsoft\Windows\Application Experience\ProgramDataUpdater",
        "\Microsoft\Windows\Autochk\Proxy",
        "\Microsoft\Windows\Customer Experience Improvement Program\Consolidator",
        "\Microsoft\Windows\Customer Experience Improvement Program\UsbCeip",
        "\Microsoft\Windows\DiskDiagnostic\Microsoft-Windows-DiskDiagnosticDataCollector",
        "\Microsoft\Windows\Maintenance\WinSAT",
        "\Microsoft\Windows\Media Center\ActivateWindowsSearch",
        "\Microsoft\Windows\Media Center\ConfigureInternetTimeService",
        "\Microsoft\Windows\Media Center\DispatchRecoveryTasks",
        "\Microsoft\Windows\Media Center\ehDRMInit",
        "\Microsoft\Windows\Media Center\InstallPlayReady",
        "\Microsoft\Windows\Media Center\mcupdate",
        "\Microsoft\Windows\Media Center\MediaCenterRecoveryTask",
        "\Microsoft\Windows\Media Center\ObjectStoreRecoveryTask",
        "\Microsoft\Windows\Media Center\OCURActivate",
        "\Microsoft\Windows\Media Center\OCURDiscovery",
        "\Microsoft\Windows\Media Center\PBDADiscovery",
        "\Microsoft\Windows\Media Center\PBDADiscoveryW1",
        "\Microsoft\Windows\Media Center\PBDADiscoveryW2",
        "\Microsoft\Windows\Media Center\PvrRecoveryTask",
        "\Microsoft\Windows\Media Center\PvrScheduleTask",
        "\Microsoft\Windows\Media Center\RegisterSearch",
        "\Microsoft\Windows\Media Center\ReindexSearchRoot",
        "\Microsoft\Windows\Media Center\SqlLiteRecoveryTask",
        "\Microsoft\Windows\Media Center\UpdateRecordPath"
    )

    foreach ($task in $tasks) {
        # -TaskPath takes only the folder (with a trailing backslash), so split off the task name
        $split = $task.LastIndexOf("\") + 1
        $taskPath = $task.Substring(0, $split)
        $taskName = $task.Substring($split)

        if (Get-ScheduledTask -TaskPath $taskPath -TaskName $taskName -ErrorAction SilentlyContinue) {
            try {
                Disable-ScheduledTask -TaskPath $taskPath -TaskName $taskName -ErrorAction Stop | Out-Null
                Write-Host "Disabled task $taskName" -ForegroundColor Green
            } catch {
                Write-Host "Could not disable task ${taskName}: $_" -ForegroundColor Yellow
            }
        }
    }

    # Disable telemetry settings
    Set-ItemProperty -Path "HKLM:\SOFTWARE\Policies\Microsoft\Windows\DataCollection" -Name "AllowTelemetry" -Value 0
    Set-ItemProperty -Path "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\DataCollection" -Name "AllowTelemetry" -Value 0
}

function Disable-XboxGameBar {
    Set-ItemProperty -Path "HKCU:\Software\Microsoft\Windows\CurrentVersion\GameDVR" -Name "AppCaptureEnabled" -Value 0
    Set-ItemProperty -Path "HKCU:\Software\Microsoft\Windows\CurrentVersion\GameDVR" -Name "GameDVR_Enabled" -Value 0
    Set-ItemProperty -Path "HKCU:\System\GameConfigStore" -Name "GameDVR_Enabled" -Value 0
    Set-ItemProperty -Path "HKCU:\Software\Microsoft\GameBar" -Name "ShowStartupPanel" -Value 0
    Set-ItemProperty -Path "HKCU:\Software\Microsoft\GameBar" -Name "Enabled" -Value 0
}

function Disable-SteamStartup {
    $steamKeys = "HKLM:\SOFTWARE\WOW6432Node\Valve\Steam", "HKLM:\SOFTWARE\Valve\Steam", "HKCU:\Software\Valve\Steam"
    if (-not ($steamKeys | Where-Object { Test-Path $_ })) {
        Write-Host "Steam is not installed. Skipping Steam startup setting" -ForegroundColor Yellow
        return
    }

    # Same as disabling Steam under Startup apps in Task Manager.
    # Set even if Steam has no startup entry yet, since Steam adds one when it first runs.
    $approved = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\Run"
    if (-not (Test-Path $approved)) { New-Item -Path $approved -Force | Out-Null }
    Set-ItemProperty -Path $approved -Name "Steam" -Type Binary -Value ([byte[]](3,0,0,0,0,0,0,0,0,0,0,0))
    Write-Host "Steam will not start on login" -ForegroundColor Green
}

function Set-WindowSnapping
{
    # Disable all window snapping settings except "When I snap a window, suggest what I can snap next to it"
    Set-ItemProperty -Path "HKCU:\Control Panel\Desktop" -Name "WindowArrangementActive" -Value 0
    Set-ItemProperty -Path "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced" -Name "SnapAssist" -Value 1
    Set-ItemProperty -Path "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced" -Name "DockMoving" -Value 0
    Set-ItemProperty -Path "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced" -Name "DockMovingEnabled" -Value 0
}

function Set-TaskBarSettings
{
    Write-Host "Setting Search Box Settings" -ForegroundColor Green
    Set-ItemProperty -Path "HKCU:\Software\Microsoft\Windows\CurrentVersion\Search" -Name "SearchboxTaskbarMode" -Value 0
    
    Write-Host "Hiding Task View button" -ForegroundColor Green
    Set-ItemProperty -Path "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced" -Name "ShowTaskViewButton" -Value 0

    Write-Host "Hiding People button" -ForegroundColor Green
    Set-ItemProperty -Path "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced" -Name "ShowPeople" -Value 0

    Write-Host "Hiding Windows Ink Workspace button" -ForegroundColor Green
    Set-ItemProperty -Path "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced" -Name "ShowWindowsInkWorkspaceButton" -Value 0

    Write-Host "Hiding Touch Keyboard button" -ForegroundColor Green
    Set-ItemProperty -Path "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced" -Name "ShowTouchKeyboardButton" -Value 0

    Write-Host "Hiding Start Menu apps list" -ForegroundColor Green
    Set-ItemProperty -Path "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced" -Name "ShowStartMenuAppsList" -Value 0

    Write-Host "Hiding Start Menu app list" -ForegroundColor Green
    Set-ItemProperty -Path "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced" -Name "ShowStartMenuAppList" -Value 0

    Write-Host "Hiding Copilot button" -ForegroundColor Green
    Set-ItemProperty -Path "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced" -Name "ShowCopilotButton" -Value 0

    Write-Host "Hiding Weather button" -ForegroundColor Green
    Set-ItemProperty -Path "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced" -Name "TaskbarDa" -Value 0

    Write-Host "Unpinning all items from the taskbar except File Explorer and Microsoft Edge" -ForegroundColor Green
    $taskbarItems = (New-Object -ComObject Shell.Application).Namespace(0).Items() | Where-Object { $_.IsPinnedToTaskbar }
    foreach ($item in $taskbarItems) {
        if ($item.Name -ne "File Explorer" -and $item.Name -ne "Microsoft Edge") {
            $item.InvokeVerb("taskbarunpin")
        }
    }
    
    #Write-Host "Moving all items to the left of the taskbar" -ForegroundColor Green
    #Set-ItemProperty -Path "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced" -Name "TaskbarAl" -Value 0

    Write-Host "Pinning File Explorer to the taskbar" -ForegroundColor Green
    $Path = (New-Object -ComObject Shell.Application).Namespace(0).ParseName("explorer.exe").Path
    $null = (New-Object -ComObject Shell.Application).Namespace(0).ParseName($Path).InvokeVerb("taskbarpin")
}

function Set-DesktopSettings
{
    Write-Host "Setting Default Windows Mode to Dark and Default App Mode to Light" -ForegroundColor Green

    # Set Default Windows Mode to Dark
    Set-ItemProperty -Path "HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize" -Name "SystemUsesLightTheme" -Value 0

    # Set Default App Mode to Light
    Set-ItemProperty -Path "HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize" -Name "AppsUseLightTheme" -Value 1
}

# Install and start the SSH service
function Install-SSHService {
    $installSSH = Read-Host "Do you want to install and enable OpenSSH Server? (y/n)"
    if ($installSSH -eq 'y') {
        Write-Host "Installing OpenSSH Server..." -ForegroundColor Green
        Add-WindowsCapability -Online -Name OpenSSH.Server~~~~0.0.1.0
        Write-Host "Starting and enabling SSH service..." -ForegroundColor Green
        Start-Service sshd
        Set-Service -Name sshd -StartupType Automatic
        Write-Host "OpenSSH Server installed and running." -ForegroundColor Green
    } else {
        Write-Host "Skipping OpenSSH Server installation." -ForegroundColor Yellow
    }
}

# Start the RDP service
function Enable-RDPService {
    $enableRDP = Read-Host "Do you want to enable Remote Desktop? (y/n)"
    if ($enableRDP -eq 'y') {
        Write-Host "Enabling Remote Desktop..." -ForegroundColor Green
        Set-ItemProperty -Path "HKLM:\System\CurrentControlSet\Control\Terminal Server" -Name "fDenyTSConnections" -Value 0
        Enable-NetFirewallRule -DisplayGroup "Remote Desktop"
        Write-Host "Remote Desktop enabled and firewall rule added." -ForegroundColor Green
    } else {
        Write-Host "Skipping Remote Desktop enablement." -ForegroundColor Yellow
    }
}

#####Start of Script#####

#Activate Windows
try {
    $activated = Test-WindowsActivation
    if (-not $activated) {
        $productKey = "CGK42-GYN6Y-VD22B-BX98W-J8JXD"
        if ($productKey -ne "") {
            Activate-WindowsWithKey -ProductKey $productKey
        } else {
            Write-Host "No product key entered. Skipping activation." -ForegroundColor Yellow
        }
    } else {
        Write-Host "Windows is already activated. Skipping activation step." -ForegroundColor Green
    }
    
    # If Windows is still not activated, run the activation script
    $activated = Test-WindowsActivation
    if (-not $activated) {
        Write-Host "Attempting alternative activation method..." -ForegroundColor Yellow
        irm https://get.activated.win | iex
    }
} catch {
    Write-Host "Error checking activation status: $_" -ForegroundColor Red
}

#Configure Windows
Write-Host "Setting UAC Settings" -ForegroundColor Cyan
Set-UACSettings

Write-Host "Disabling Telemetry" -ForegroundColor Cyan
Disable-Telemetry

Write-Host "Setting Desktop Settings" -ForegroundColor Cyan
Set-DesktopSettings

Write-Host "Setting Window Snapping Settings" -ForegroundColor Cyan
Set-WindowSnapping

Write-Host "Setting Taskbar Settings" -ForegroundColor Cyan
Set-TaskBarSettings

Write-Host "Disabling Xbox Game Bar" -ForegroundColor Cyan
Disable-XboxGameBar

#App Installations
Write-Host "Installing Windows Updates" -ForegroundColor Cyan
Start-Job -ScriptBlock { Install-WindowsUpdates } -Name "Windows Updates"

Write-Host "Removing Windows Bloatware" -ForegroundColor Cyan
Remove-WindowsBloat
Remove-SponsoredApps

Write-Host "Installing Winget" -ForegroundColor Cyan
Install-Winget

Write-Host "Installing Winget Apps" -ForegroundColor Cyan
Install-WingetApps

Write-Host "Installing Office Suite" -ForegroundColor Cyan
Install-Office

Write-Host "Installing Optional Components" -ForegroundColor Cyan
Install-Optionals
Disable-SteamStartup

Write-Host "Extra Features" -ForegroundColor Cyan
Enable-RDPService
Install-SSHService

Write-Host ""

#Remove Items from Desktop
Write-Host "Removing all items from the Desktop" -ForegroundColor Cyan
$desktopPaths = @(
    [System.Environment]::GetFolderPath('Desktop'),
    "$env:PUBLIC\Desktop"
)
foreach ($path in $desktopPaths) {
    Get-ChildItem -Path $path | Remove-Item -Force -Recurse
}


#####End of Script#####
Write-Host "Windows Configuration Complete!" -ForegroundColor Green
Write-Host "Rebooting your computer..." -ForegroundColor Green
shutdown -r