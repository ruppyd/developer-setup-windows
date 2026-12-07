[CmdletBinding()]
Param(
    [Parameter(Mandatory)]
    # Full Name required for Git Configuration
    [string] $FullName,

    [Parameter(Mandatory)]
    # Email address required for Git Configuration
    [string] $Email,

    [Parameter()]
    # Enable Developer Nerd Addons
    [switch] $NerdConfig,

    [Parameter()]
    # Additional software to install via winget, by winget ID (e.g. Mozilla.Firefox)
    [string[]] $WingetId
)

#Requires -RunAsAdministrator
#Requires -PSEdition Desktop

# Verify PowerShell 7 is installed before doing anything else
if (-Not (Get-Command -Name pwsh.exe -ErrorAction SilentlyContinue) -and
    -Not (Test-Path -Path "$env:ProgramFiles\PowerShell\7\pwsh.exe"))
{
    Write-Error "PowerShell 7 is not installed. Install Powershell 7.6 LTS (winget install --id Microsoft.PowerShell --version 7.6.10.0 --exact --source winget --scope machine --installer-type wix) and re-run this script." -ErrorAction Stop
}

function InstallModule {
    Param(
        [Parameter(Mandatory)]
        [string]$Name,

        [Parameter()]
        [hashtable]$AdditionalParameters
    )

    [hashtable]$parms = @{Name=$Name; Force=$true}
    if ($AdditionalParameters) {$parms += $AdditionalParameters}

    if ((Get-InstalledModule -Name $Name | Select -ExpandProperty Version) -lt (Find-Module -Name $Name | select -ExpandProperty Version))
    {
        Install-Module @parms
    }
}

function RemoveFolder {
    Param(
        [Parameter(Mandatory)]
        [string[]]$Path
    )

    foreach ($p in $Path)
    {
        if (Test-Path -Path $p)
        {
            Remove-Item -Path $p -Recurse -Force -Confirm:$false
        }
    }
}

function NewSettingsFile {
    Param(
        [Parameter(Mandatory)]
        [System.IO.FileInfo]$File,

        [Parameter()]
        [string]$Value = ""
    )

    try {
        New-Item -Path $File -ItemType File -Value $Value -Force -ErrorAction Stop
    }
    catch {
        Write-Error "Could not create settings file: $File"
    }
}

function GetSettingsFromJsonFile {
    Param(
        [Parameter(Mandatory)]
        [System.IO.FileInfo]$File
    )

    try {
        Get-Content -Path $File -Raw -ErrorAction Stop | ConvertFrom-Json
    }
    catch [System.Management.Automation.ItemNotFoundException] {
        $File = NewSettingsFile -File $File
        Get-Content -Path $File -Raw -ErrorAction Stop | ConvertFrom-Json
    }
}

function UpdatePowershellProfile {
    Param(
        [Parameter(Mandatory)]
        [System.IO.FileInfo]$ProfilePath,

        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string[]]$Content
    )

    $path = $ProfilePath.FullName

    if (Test-Path -LiteralPath $path -PathType Leaf)
    {
        # Separate the new content from the existing profile content
        Add-Content -LiteralPath $path -Value "`r"
    }
    else
    {
        # Create the profile (and any missing parent folders) before adding content
        New-Item -Path $path -ItemType File -Force -ErrorAction Stop | Out-Null
    }

    Add-Content -LiteralPath $path -Value $Content
}

function InstallWingetPackage {
    Param(
        [Parameter(Mandatory)]
        [string]$Id
    )

    winget install --id $Id -e --source winget --silent --accept-package-agreements --accept-source-agreements --disable-interactivity
    if ($LASTEXITCODE -ne 0) {
        Write-Warning "winget install for '$Id' exited with code $LASTEXITCODE"
    }
}


# Update Nuget and PowerShellGet Package Providers
if ((Get-PackageProvider -Name Nuget | Select -ExpandProperty Version) -lt (Find-PackageProvider -Name nuget | select -ExpandProperty Version))
{
    Install-PackageProvider -Name NuGet -MinimumVersion 2.8.5.208 -Force
}
Set-PSRepository -Name PSGallery -InstallationPolicy Trusted
InstallModule -Name PowerShellGet -AdditionalParameters @{AllowClobber=$true}
Remove-Module -Name PackageManagement,PowerShellGet -Force
Import-Module -Name PackageManagement -MinimumVersion 1.4.8.1
Import-Module -Name PowerShellGet -MinimumVersion 2.2.5
$PowershellGetPath = @(
"$env:SystemDrive\Program Files (x86)\WindowsPowerShell\Modules\PowerShellGet\1.0.0.1",
"$env:SystemDrive\Program Files\WindowsPowerShell\Modules\PowerShellGet\1.0.0.1"
)
RemoveFolder -Path $PowershellGetPath


# Update built-in PSReadLine module
Remove-Module -Name PSReadline -Force -ErrorAction SilentlyContinue
InstallModule -Name PSReadLine
$PsReadLinePath = @(
"$env:SystemDrive\Program Files (x86)\WindowsPowerShell\Modules\PSReadLine\2.0.0",
"$env:SystemDrive\Program Files\WindowsPowerShell\Modules\PSReadLine\2.0.0"
)
RemoveFolder -Path $PsReadLinePath


# Update Pester binaries
$PesterModules = @(
"$env:SystemDrive\Program Files\WindowsPowerShell\Modules\Pester\3.4.0",
"$env:SystemDrive\Program Files (x86)\WindowsPowerShell\Modules\Pester\3.4.0"
)
foreach ($module in $PesterModules) {
    if (Test-Path -Path $module) {
        takeown /F $module /A /R
        icacls $module /reset
        icacls $module /grant "*S-1-5-32-544:F" /inheritance:d /T
        Remove-Item -Path $module -Recurse -Force -Confirm:$false
    }
}
InstallModule -Name Pester

# Install Winget (Windows 10 only)
# Windows 11 reports major version 10 as well, so build 22000 or higher is treated as Windows 11
$osVersion = [System.Environment]::OSVersion.Version
$isWindows10 = ($osVersion.Major -eq 10 -and $osVersion.Build -lt 22000)
if ($isWindows10)
{
    if (-Not (Get-AppxPackage | ? {$_.PackageFamilyName -eq "Microsoft.DesktopAppInstaller_8wekyb3d8bbwe"}))
    {
        Add-AppxPackage -RegisterByFamilyName -MainPackage Microsoft.DesktopAppInstaller_8wekyb3d8bbwe
    }
}

# Install required Development software via Winget
InstallWingetPackage -Id Git.Git
InstallWingetPackage -Id Microsoft.VisualStudioCode


# Install additional software via Winget by ID
foreach ($id in $WingetId) {
    InstallWingetPackage -Id $id
}

# Reload PATH environment
$env:Path = [System.Environment]::GetEnvironmentVariable("Path","Machine") + ";" + [System.Environment]::GetEnvironmentVariable("Path","User")

if ($isWindows10)
{
    # Launch Windows Terminal to ensure default settings are loaded
    # Couldn't figure out how to close.  The wt.exe process is passed to a child process and that PID is not returned.
    Start-Process -FilePath wt.exe
}

# Git Config
git config --system init.defaultbranch main
git config --global user.name $FullName
git config --global user.email $Email
git config --global core.editor "\`"$env:LOCALAPPDATA\Programs\Microsoft VS Code\bin\code\`" --wait"

# Generate SSH Key Pair
ssh-keygen -t ed25519 -C "SSH Key for Gitlab" -f $env:USERPROFILE/.ssh/gitlab -q -N '""'

# Powershell Core
# Update builtin PSReadLine Module
pwsh -Command {Install-Module -Name PSReadLine -Force}
# Install Pester
pwsh -Command {Install-Module -Name Pester -Force}

# Nerd Config - For super Dev Nerds
if ($NerdConfig.IsPresent)
{
    # Oh My Posh Installation
    InstallWingetPackage -Id JanDeDobbeleer.OhMyPosh

    # Terminal Icons, Posh-Git Installation
    pwsh -Command {Install-Module -Name Terminal-Icons -Force}
    pwsh -Command {Install-Module -Name posh-git -Force}

    # Install a Nerd Font (for now Caskaydia Code only)
    $nerdFontName = "CaskaydiaCove Nerd Font Mono"
    # Oh My Posh is installed as an MSIX package, so locate the executable instead of using a fixed path
    $env:Path = [System.Environment]::GetEnvironmentVariable("Path","Machine") + ";" + [System.Environment]::GetEnvironmentVariable("Path","User")
    $ohMyPosh = (Get-Command -Name oh-my-posh.exe -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1).Source
    if (-Not $ohMyPosh)
    {
        $ohMyPoshPackage = Get-AppxPackage -Name "ohmyposh.cli" -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($ohMyPoshPackage)
        {
            $ohMyPosh = Get-ChildItem -Path $ohMyPoshPackage.InstallLocation -Filter oh-my-posh.exe -Recurse -ErrorAction SilentlyContinue |
                Select-Object -First 1 -ExpandProperty FullName
        }
    }
    if (-Not $ohMyPosh) { throw "Could not locate oh-my-posh.exe. Verify JanDeDobbeleer.OhMyPosh installed correctly." }
    & $ohMyPosh font install CascadiaCode
    

    # Set Windows Terminal Default Font
    $terminalSettingsFile = "$env:LOCALAPPDATA\Packages\Microsoft.WindowsTerminal_8wekyb3d8bbwe\LocalState\settings.json"
    $terminalSettings = GetSettingsFromJsonFile -File $terminalSettingsFile
    if (-Not $terminalSettings.profiles.defaults.font) {
        $terminalSettings.profiles.defaults | Add-Member -MemberType NoteProperty -Name font -Value ([PSCustomObject]@{face="$nerdFontName"})
    }
    else
    {
        if (-Not $terminalSettings.profiles.defaults.font.face)
        {
            $terminalSettings.profiles.defaults.font | Add-Member -MemberType NoteProperty -Name face -Value "$nerdFontName"
        }
        else
        {
            $terminalSettings.profiles.defaults.font.face = $nerdFontName
        }
    }
    $terminalSettings | ConvertTo-Json -Depth 10 | Set-Content -Path $terminalSettingsFile

    # Set VSCode Terminal Default Font
    $vsCodeSettingsFile = "$env:APPDATA\Code\User\settings.json"
    $vsCodeSettings = GetSettingsFromJsonFile -File $vsCodeSettingsFile
    if ($null -eq $vsCodeSettings) { [pscustomobject]$vsCodeSettings = @{} }
    if (-Not $vsCodeSettings.'terminal.integrated.fontFamily')
    {
        $vsCodeSettings | Add-Member -MemberType NoteProperty -Name 'terminal.integrated.fontFamily' -Value $nerdFontName
    }
    else
    {
        $vsCodeSettings.'terminal.integrated.fontFamily' = $nerdFontName
    }
    $vsCodeSettings | ConvertTo-Json -Depth 10 | Set-Content -Path $vsCodeSettingsFile

    # Update Powershell PROFILE to load Oh My Posh, Terminal Icons, posh-git
    $powershellProfile = & pwsh -Command {$PROFILE}
    
    # Contents of the PowerShell 7 profile (single-quoted here-string, so nothing is expanded)
    $addToProfile = @'
oh-my-posh init pwsh | Invoke-Expression
Import-Module -Name Terminal-Icons
Import-Module -Name posh-git
Function ConvertFrom-Base64($base64) {
    return [System.Text.Encoding]::ASCII.GetString([System.Convert]::FromBase64String($base64))
}
Function ConvertTo-Base64($plain) {
    return [Convert]::ToBase64String([Text.Encoding]::ASCII.GetBytes($plain))
}
function Get-ComputerUptime {
    param (
        # Computer Name
        [Parameter()]
        [String]
        $ComputerName = "."
    )
    (Get-Date) - (Get-CimInstance Win32_OperatingSystem -ComputerName $ComputerName).LastBootupTime
}

# Source - https://stackoverflow.com/a/47869761
# Posted by Mathis Michel, modified by community. See post 'Timeline' for change history
# Retrieved 2026-08-20, License - CC BY-SA 4.0

#Adapted from https://gist.github.com/altrive/5329377
#Based on <http://gallery.technet.microsoft.com/scriptcenter/Get-PendingReboot-Query-bdb79542>
function Test-PendingReboot {
    if (Get-ChildItem "HKLM:\Software\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending" -EA Ignore) { return $true }
    if (Get-Item "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired" -EA Ignore) { return $true }
    if (Get-ItemProperty "HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager" -Name PendingFileRenameOperations -EA Ignore) { return $true }
    try { 
        $util = [wmiclass]"\\.\root\ccm\clientsdk:CCM_ClientUtilities"
        $status = $util.DetermineIfRebootPending()
        if (($status -ne $null) -and $status.RebootPending) {
            return $true
        }
    }
    catch { }

    return $false
}

function Invoke-AWSControlTowerExecutionRole {
    [CmdletBinding()]
    param (
        # AWS Account Id where to perform role elevation
        [Parameter(Mandatory)]
        [ValidatePattern('^\d{12}$')]
        [string]
        $AccountId,

        # Role Session Name
        [Parameter()]
        [string]
        $SessionName = "ElevatedRole",

        # AWS Profile Name of the AWS Management Account with privileges to elevate to AWSControlTowerExecution
        [Parameter()]
        [string]
        $ProfileName = "mgmt-admin"
    )

    $awsCli = Get-Command aws -CommandType Application -ErrorAction SilentlyContinue

    if (-not $awsCli) {
        Write-Error "AWS CLI executable (aws.exe) not found in PATH."
        return
    }

    try {
        $response = aws sts assume-role --role-arn arn:aws:iam::${AccountId}:role/AWSControlTowerExecution --role-session-name $SessionName --profile $ProfileName --region us-east-1 --output json 2>&1

        if ($LASTEXITCODE -ne 0) {
            $awsError = $response -join "`n"
            throw "AWS assume-role failed: $awsError"
        }

        $tmpCredentials = $response | ConvertFrom-Json -ErrorAction Stop

        $env:AWS_ACCESS_KEY_ID = $tmpCredentials.Credentials.AccessKeyId
        $env:AWS_SECRET_ACCESS_KEY = $tmpCredentials.Credentials.SecretAccessKey
        $env:AWS_SESSION_TOKEN = $tmpCredentials.Credentials.SessionToken

        aws sts get-caller-identity
    }
    catch {
        Write-Error "$_"
    }
    
}

function Remove-AWSControlTowerExecutionRole {
    remove-item -Path Env:\AWS_ACCESS_KEY_ID,Env:\AWS_SECRET_ACCESS_KEY,Env:\AWS_SESSION_TOKEN -ErrorAction SilentlyContinue

    Write-Verbose "Removed environment variables: AWS_ACCESS_KEY_ID, AWS_SECRET_ACCESS_KEY, AWS_SESSION_TOKEN"

    if ($null -ne $Env:AWS_PROFILE) {Write-Host "AWS Profile (Environment variable): $Env:AWS_PROFILE"}
    
    Write-Host "Your current AWS session should have returned to the default profile set."

    aws sts get-caller-identity
}
'@

    # Windows PowerShell 5.1 gets the same profile without the Oh My Posh, Terminal Icons and posh-git lines
    $excludeFromWindowsPowershell = @(
        "oh-my-posh init pwsh | Invoke-Expression",
        "Import-Module -Name Terminal-Icons",
        "Import-Module -Name posh-git"
    )
    $addToWindowsPowershellProfile = ($addToProfile -split "\r?\n") | Where-Object { $_ -notin $excludeFromWindowsPowershell }
    $windowsPowershellProfile = $PROFILE.CurrentUserCurrentHost

    UpdatePowershellProfile -ProfilePath $powershellProfile -Content $addToProfile
    UpdatePowershellProfile -ProfilePath $windowsPowershellProfile -Content $addToWindowsPowershellProfile
}
