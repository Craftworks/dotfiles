# Shared PowerShell profile fragment (Windows counterpart of .bashrc).
# Install-Dotfiles.ps1 adds one line to $PROFILE.CurrentUserAllHosts that
# dot-sources this file; edit here, not in $PROFILE.
# Machine-specific overrides go in powershell/profile.local.ps1 (gitignored).

if (Get-Command nvim -CommandType Application -ErrorAction SilentlyContinue) {
    $env:EDITOR = 'nvim'
    Set-Alias -Name vi -Value nvim
    Set-Alias -Name vim -Value nvim
}

$dotfilesLocalProfile = Join-Path $PSScriptRoot 'profile.local.ps1'
if (Test-Path -LiteralPath $dotfilesLocalProfile) {
    . $dotfilesLocalProfile
}
Remove-Variable dotfilesLocalProfile
