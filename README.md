# Developer Setup for Windows OS
This Powershell script prepares a Windows PC for development.  It does the following:
- Updates the Powershell package tooling.  The NuGet provider is updated, and PowerShellGet is updated and its stale built-in version is removed.
- Replaces outdated built-in Powershell modules (PSReadLine and Pester) with current versions, in both Windows Powershell 5.1 and Powershell 7.  The old built-in Pester 3.4.0 and PSReadLine 2.0.0 modules are removed.
- Installs winget on Windows 10 and uses it to install Git and VSCode.  Additional software can be installed by passing winget package IDs.
- Configures Git with your name, email, `main` as the default branch, and VSCode as the editor.
- Generates an SSH key pair for use with Gitlab.
- Optionally (`-NerdConfig`) sets up Oh My Posh, Terminal-Icons, posh-git and a Nerd Font for the terminal and VSCode.
## Installation
> Prerequisites:
> - The script must run as Administrator and on Windows Powershell 5.1.
> - Powershell 7.6 LTS must already be installed.  The script checks for it before doing anything else and stops with an error if it is missing.  Install it with:
>   ```
>   winget install --id Microsoft.PowerShell --version 7.6.10.0 --exact --source winget --scope machine --installer-type wix
>   ```

> **⚠️ WARNING:** Do not install the latest Powershell version (7.7).  Microsoft only ships the 7.7 installer as an MSIX package, and the MSIX installer has major issues.  Stay on Powershell 7.6 LTS, which still provides the WiX (MSI) installer, by using the command above.

```
DevSetup.ps1 -FullName "Your Name" -Email "youremail@domain.com"
```
Add the `-NerdConfig` switch parameter to spice up your Powershell terminal with Oh My Posh:
```
DevSetup.ps1 -FullName "Your Name" -Email "youremail@domain.com" -NerdConfig
```
Add the `-WingetId` parameter to install additional software via winget.  It accepts one or more winget package IDs, which are installed silently after the default developer tools.  Use `winget search <name>` to find an ID.
```
DevSetup.ps1 -FullName "Your Name" -Email "youremail@domain.com" -WingetId Mozilla.Firefox,7zip.7zip,Postman.Postman
```
The parameters can be combined:
```
DevSetup.ps1 -FullName "Your Name" -Email "youremail@domain.com" -NerdConfig -WingetId Mozilla.Firefox
```
## Notes
- On Windows 10 the script installs winget (App Installer).  On Windows 11 this step is skipped.
- With `-NerdConfig`, the Powershell 7 profile is updated with Oh My Posh, Terminal-Icons, posh-git and a set of helper functions.  The Windows Powershell 5.1 profile gets the same helper functions without the Oh My Posh, Terminal-Icons and posh-git lines.  Profile files are created if they do not exist.
- Oh My Posh is installed as an MSIX package.  The script locates `oh-my-posh.exe` automatically to install the Nerd Font.
## Roadmap
- Make a suggestion for a new feature!