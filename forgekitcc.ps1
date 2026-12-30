#Requires -Version 5.1
<#
  ForgeKitCC - portable C/C++ toolchain manager for Windows.
  MSVC (VS 2022 toolset) + Windows SDK + clang-cl (LLVM) + CMake + Ninja + Python,
  and optionally VS Code and the .NET SDK, in one folder, without installing Visual Studio and without admin rights.

  Run it through forgekitcc.bat. Without a command it opens the interactive menu.
#>
# No param() block on purpose: every argument (including -v, -q, --verbose) arrives in $args.
$Command = 'menu'
$Rest = @()
$allArgs = @($args | ForEach-Object { [string]$_ })
if ($allArgs.Count -gt 0) {
  if ($allArgs[0].StartsWith('-')) { $Rest = $allArgs }
  else { $Command = $allArgs[0]; $Rest = @($allArgs | Select-Object -Skip 1) }
}

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
try {
  [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
} catch {}

$Root = $PSScriptRoot.TrimEnd('\', '/')
foreach ($module in 'Core', 'Net', 'Versions', 'Install', 'Env', 'Rust', 'Python', 'Menu') {
  . (Join-Path (Join-Path $Root 'lib') "$module.ps1")
}

# ------------------------------------------------------------ options
$Flags = @($Rest | Where-Object { $_ -and ($_ -like '--*' -or $_ -in @('-v', '-q')) })
if ($Command -eq 'run') { $Flags = @() }   # everything after "run" belongs to the command
$Names = @($Rest | Where-Object { $_ -and $Flags -notcontains $_ })
if ($Flags -contains '--verbose' -or $Flags -contains '-v') { $script:Verbosity = 2 }
if ($Flags -contains '--quiet' -or $Flags -contains '-q')   { $script:Verbosity = 0 }
if ($Flags -contains '--accept-license') { $script:AcceptLicense = $true }
$FullCheck = $Flags -contains '--full'
$InitVSCode = $Flags -contains '--init'
$AllVersions = $Flags -contains '--all'
foreach ($f in $Flags) {
  if ($f -notin @('--verbose', '-v', '--quiet', '-q', '--accept-license', '--full', '--init', '--all')) {
    Write-Host "Unknown option '$f'. See: forgekitcc help" -ForegroundColor Yellow
    exit 1
  }
}

function Show-Help {
  $names = ($script:Tools | ForEach-Object { $_.name }) -join ', '
  Write-Host @"
$AppName v$AppVersion - portable C/C++ toolchain for Windows

Usage: forgekitcc [command] [tools] [options]

  (no command)        Open the interactive menu
  status              Installed and available versions
  versions [tools]    Versions you can install, newest first (--all: every one)
  update [tools]      Install missing tools and update the rest
  install [tools]     Install missing tools only
  install cmake@4.1   Install that version, older or newer, and stay on it
  update cmake@latest Go back to following the newest version
  repair [tools]      Reinstall tools (fixes damaged installs)
  verify [tools]      Check that the installed files are complete
  verify --full       Also check file contents and build a test program
  env                 Load the build environment into this console
  run <cmd> [args]    Run one command with the build environment, e.g. run cargo build
                      or run dotnet build (needs: install dotnet)
  code [folder]       Open VS Code with the build environment (needs: install vscode)
  code --init         Also add build (Ctrl+Shift+B) and debug (F5) settings
  rust enable         Let cargo use this MSVC from any terminal (writes your Cargo config)
  rust disable        Remove that block from your Cargo config
  rust status         Show whether it is active and whether its paths exist
  path add | remove   Add or remove the tools in your user PATH
  path fix            Replace or remove ForgeKitCC entries in your PATH that are stale
  clean               Delete downloads, temporary folders and old MSVC versions
  version             Show the ForgeKitCC version
  help                Show this help

Tools:   $names (default: all; vscode and dotnet are optional)
Options: --verbose (-v)     more detail on screen
         --quiet (-q)       only errors and the final summary
         --accept-license   accept the Visual Studio Build Tools license

Logs: logs\   Settings: tools.json   Guide: GUIDE.md
"@
}

# ------------------------------------------------------------ main
$internal = $Command -like 'internal-*'
try {
  $script:Tools = @(Import-Config)
  if (-not $internal -and $Command -notin @('help', 'version')) { Start-Log (@($Command) + @($Rest) -join ' '); Sync-KitLocation }

  $ok = $true
  switch ($Command.ToLower()) {
    'menu'    { Show-Menu }
    'status'  { Show-Status }
    'versions' { $ok = Show-Versions $Names -All:$AllVersions }
    'update'  { $ok = Invoke-UpdateRequest $Names }
    'install' { $ok = Invoke-UpdateRequest $Names -MissingOnly }
    'repair'  { $ok = Invoke-UpdateRequest $Names -Force }
    'verify'  {
      $bad = @(Invoke-Verify $Names -Full:$FullCheck)
      Close-StatusLine
      if ($bad.Count -eq 0) { Write-Summary "`nEverything is fine." 'Green' }
      else {
        $tools = @($bad | Where-Object { Get-Tool $_ })
        if ($tools.Count -gt 0) { Write-Summary "`nTo fix it, run: forgekitcc repair $($tools -join ' ')" 'Yellow' }
        $ok = $false
      }
      Show-PathAndVsWarnings
    }
    'doctor'  { $ok = Invoke-TestBuild }
    'run'     {
      # forgekitcc.bat handles "run" itself; this path serves forgekitcc.ps1 called directly.
      if ($Rest.Count -eq 0) { throw 'usage: forgekitcc run <command> [arguments]' }
      Import-BuildEnv
      $line = ($Rest | ForEach-Object { Format-Arg $_ }) -join ' '
      Write-Log 'CMD' $line
      & cmd.exe /d /s /c "`"$line`""
      exit $LASTEXITCODE
    }
    'code'    {
      $folder = ''
      if ($Names.Count -gt 0) { $folder = $Names[0] }
      Open-VSCode $folder -Init:$InitVSCode
    }
    'clean'   { Invoke-Clean }
    'path' {
      $sub = ''
      if ($Names.Count -gt 0) { $sub = $Names[0].ToLower() }
      switch ($sub) {
        'add'    { Invoke-SetPath }
        'remove' { Invoke-SetPath -Remove }
        'fix'    { Invoke-PathFix }
        default  { throw 'usage: forgekitcc path add | remove | fix' }
      }
    }
    'rust' {
      $sub = ''
      if ($Names.Count -gt 0) { $sub = $Names[0].ToLower() }
      switch ($sub) {
        'enable'  { Invoke-RustEnable }
        'disable' { Invoke-RustDisable }
        'status'  { $ok = Invoke-RustStatus }
        default   { throw 'usage: forgekitcc rust enable | disable | status' }
      }
    }
    'version' { Write-Host "$AppName v$AppVersion" }
    'help'    { Show-Help }
    # Used by forgekitcc.bat
    'internal-env'    { Write-EnvLines }
    'internal-notify' { Invoke-Notify }
    default {
      Write-Host "Unknown command '$Command'." -ForegroundColor Yellow
      Write-Host ''
      Show-Help
      exit 1
    }
  }
  Close-StatusLine
  if (-not $ok) { exit 1 }
} catch {
  Close-StatusLine
  if ($internal) { exit 1 }
  Write-Err "ERROR: $(Get-ShortError $_)"
  Write-Log 'ERROR' ($_ | Out-String)
  $h = Get-LogHint
  if ($h) { Write-Host "       $h" }
  exit 1
}
