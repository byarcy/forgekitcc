# ForgeKitCC - Environment: build console variables, test build and user PATH.

# Extra variables set in the build console, on top of what MSVC's setup_x64.bat sets.
# They help other tools (Rust/cargo, Python setuptools, CMake) use the portable MSVC.
# Paths use the "current" aliases when they exist, so nothing that copies them breaks on an update.
function Get-CompatVars([switch]$MsvcOnly) {
  $vars = [ordered]@{}
  $m = Get-MsvcLayout
  if ($m -and $m.VcVersion) {
    $vars['VSINSTALLDIR']        = "$($m.Root)\"
    $vars['VCINSTALLDIR']        = (Join-Path $m.Root 'VC') + '\'
    $vars['VCToolsInstallDir']   = "$($m.VcToolsDir)\"
    $vars['VCToolsVersion']      = $m.VcVersion
    $vars['VisualStudioVersion'] = '17.0'
    $vars['VSCMD_ARG_HOST_ARCH'] = 'x64'
    $vars['VSCMD_ARG_TGT_ARCH']  = 'x64'
    if ($m.SdkVersion) {
      $vars['WindowsSdkDir']        = "$($m.SdkDir)\"
      $vars['WindowsSDKVersion']    = "$($m.SdkVersion)\"
      $vars['WindowsSdkBinPath']    = (Join-Path $m.SdkDir 'bin') + '\'
      $vars['WindowsSdkVerBinPath'] = "$($m.SdkBin)\"
      $vars['UniversalCRTSdkDir']   = "$($m.SdkDir)\"
      $vars['UCRTVersion']          = $m.SdkVersion
    }
    if ($MsvcOnly) { return $vars }
    $vars['DISTUTILS_USE_SDK'] = '1'      # Python setuptools: use cl/link from PATH
    $vars['MSSdk']             = '1'
  }
  if ($MsvcOnly) { return $vars }
  $vars['CMAKE_GENERATOR'] = 'Ninja'      # default generator when a project does not choose one
  $vars['FORGEKITCC_ENV']  = '1'
  $dotnet = Get-DotnetVars
  foreach ($k in $dotnet.Keys) { $vars[$k] = $dotnet[$k] }
  return $vars
}

function Get-DotnetTool { return ($script:Tools | Where-Object { $_.type -eq 'dotnet' } | Select-Object -First 1) }

# Variables for the kit's .NET SDK; none when it is not installed. They are never set for the user:
# a permanent DOTNET_ROOT would stop other .NET programs from finding their runtime.
function Get-DotnetVars {
  $vars = [ordered]@{}
  $t = Get-DotnetTool
  if (-not $t -or -not (Test-ToolPresent $t)) { return $vars }
  $vars['DOTNET_ROOT']                 = Get-ToolDir $t
  $vars['DOTNET_MULTILEVEL_LOOKUP']    = '0'
  $vars['DOTNET_CLI_TELEMETRY_OPTOUT'] = '1'
  $vars['DOTNET_NOLOGO']               = '1'
  # Without this, the first command of a new SDK adds %USERPROFILE%\.dotnet\tools to the user PATH.
  $vars['DOTNET_ADD_GLOBAL_TOOLS_TO_PATH'] = 'false'
  return $vars
}

# The dotnet.exe that a new terminal finds before the kit's, or ''. Windows puts the machine PATH
# before the user PATH, so an installed .NET (even one without SDK) wins over "path add".
function Get-OtherDotnet {
  $t = Get-DotnetTool
  if (-not $t -or -not (Test-ToolPresent $t)) { return '' }
  foreach ($scope in 'Machine', 'User') {
    foreach ($e in ([string][Environment]::GetEnvironmentVariable('Path', $scope) -split ';')) {
      $dir = [Environment]::ExpandEnvironmentVariables($e).Trim().Trim('"').TrimEnd('\')
      if (-not $dir -or -not (Test-Path -LiteralPath "$dir\dotnet.exe" -PathType Leaf)) { continue }
      if ($dir -ieq (Get-ToolDir $t)) { return '' }
      return "$dir\dotnet.exe"
    }
  }
  return ''
}

function Show-DotnetWarning {
  $other = Get-OtherDotnet
  if (-not $other) { return }
  Write-Warn "In a normal terminal, 'dotnet' is $other, not the ForgeKitCC one."
  Write-Warn '  To use the ForgeKitCC SDK: forgekitcc run dotnet <arguments>, or the build console.'
}

# Called at startup. When the kit folder was moved, the aliases (which store absolute paths) are
# retargeted and everything written outside the kit is regenerated. Never throws.
function Sync-KitLocation {
  try {
    $s = Read-State
    $old = ''
    if ($s) { $old = [string](Get-Prop $s 'root' '') }
    if ($old -ieq $Root) { return }
    if ($old) { Write-Log 'INFO' "ForgeKitCC was moved from $old to $Root." }
    Write-State @{ root = $Root }
    [void](Initialize-MsvcLayout)
    if ($old) { Sync-RustConfig -MovedFrom $old; Initialize-PythonCommands -Force }
  } catch { Write-Log 'WARN' "Sync-KitLocation: $($_.Exception.Message)" }
}

# The whole build environment as NAME=VALUE pairs: the same INCLUDE, LIB and PATH entries that
# msvc\setup_x64.bat sets, built from the "current" aliases, plus the variables above.
# (setup_x64.bat itself is not called: it would put the versioned paths back.)
function Get-BuildEnvLines {
  Sync-KitLocation
  Initialize-PythonCommands
  $m = Initialize-MsvcLayout
  if (-not $m -or -not $m.VcVersion -or -not (Test-Path $m.Setup)) { return @() }   # nothing when MSVC is missing
  $e = Get-MsvcEnv $m
  $lines = @("FKCC_SETUP=$($m.Setup)")
  $lines += 'FKCC_PATHS=' + ((@(Get-OurDirs) + @($e.Bin)) -join ';')
  $lines += 'INCLUDE=' + ($e.Include -join ';')
  $lines += 'LIB=' + ($e.Lib -join ';')
  $vars = Get-CompatVars
  foreach ($k in $vars.Keys) { $lines += "$k=$($vars[$k])" }
  return $lines
}

# Lines read by forgekitcc.bat.
function Write-EnvLines { Get-BuildEnvLines | ForEach-Object { Write-Output $_ } }

# Loads the same environment into this PowerShell process (used by the test builds and "code").
function Import-BuildEnv {
  $lines = @(Get-BuildEnvLines)
  if ($lines.Count -eq 0) { throw 'MSVC is not installed. Run: forgekitcc update' }
  foreach ($line in $lines) {
    if ($line -notmatch '^([^=]+)=(.*)$') { continue }
    $k = $Matches[1]; $v = $Matches[2]
    if ($k -eq 'FKCC_SETUP') { continue }
    if ($k -eq 'FKCC_PATHS') { $env:Path = $v + ';' + $env:Path; continue }
    [Environment]::SetEnvironmentVariable($k, $v, 'Process')
  }
}

# Builds and runs a small C++ program with clang-cl and with cl.
function Invoke-TestBuild {
  $ok = $true
  try { Import-BuildEnv } catch { Write-Status " build    FAILED: $(Get-ShortError $_)" 'Red' -Final; return $false }
  $dir = Join-Path $Root '_tmp_testbuild'
  Reset-Dir $dir
  Set-Content -Path (Join-Path $dir 'CMakeLists.txt') -Encoding ASCII -Value @(
    'cmake_minimum_required(VERSION 3.20)',
    'project(forgekitcc_test CXX)',
    'set(CMAKE_CXX_STANDARD 20)',
    'add_executable(hello main.cpp)'
  )
  Set-Content -Path (Join-Path $dir 'main.cpp') -Encoding ASCII -Value @(
    '#include <iostream>',
    '#include <string>',
    '#include <vector>',
    'int main() { std::vector<std::string> v{"forge", "kit"}; std::cout << "hello " << v.size() << "\n"; }'
  )
  foreach ($cc in 'clang-cl', 'cl') {
    $label = " {0,-7}" -f $cc
    Write-Status "$label  test build"
    $build = Join-Path $dir "build-$cc"
    try {
      Invoke-Capture 'cmake' @('-S', $dir, '-B', $build, '-G', 'Ninja', "-DCMAKE_CXX_COMPILER=$cc") | Out-Null
      Invoke-Capture 'cmake' @('--build', $build) | Out-Null
      $run = Invoke-Capture (Join-Path $build 'hello.exe')
      if (($run -join '') -notmatch 'hello 2') { throw 'the test program gave a wrong result' }
      Write-Status "$label  test build ok" 'Green' -Final
    } catch {
      $ok = $false
      Write-Status "$label  test build FAILED: $(Get-ShortError $_)" 'Red' -Final
      $script:LastOutput | Select-Object -Last 8 | ForEach-Object { Write-Detail "      $_" }
    }
  }
  Remove-Dir $dir
  if (-not $ok) { $h = Get-LogHint; if ($h) { Write-Summary "      $h" } }
  return $ok
}

# ============================================================ user PATH
function Test-OurDir([string]$Dir) {
  $d = $Dir.TrimEnd('\')
  return ($d -ieq $Root -or $d.StartsWith("$Root\", [StringComparison]::OrdinalIgnoreCase))
}

function Set-UserPath([switch]$Remove) {
  $key = Get-Item 'HKCU:\Environment'
  $current = [string]$key.GetValue('Path', '', 'DoNotExpandEnvironmentNames')
  $others = @($current -split ';' | Where-Object { $_ -and -not (Test-OurDir $_) })
  if ($Remove) { $new = $others } else { $new = @(Get-OurDirs) + $others }
  New-ItemProperty -Path 'HKCU:\Environment' -Name 'Path' -Value ($new -join ';') -PropertyType ExpandString -Force | Out-Null
  # SetEnvironmentVariable also tells Windows that the environment changed.
  if ($Remove) { [Environment]::SetEnvironmentVariable('FORGEKITCC_ROOT', $null, 'User') }
  else         { [Environment]::SetEnvironmentVariable('FORGEKITCC_ROOT', $Root, 'User') }
  Write-Log 'INFO' "User PATH updated (remove=$Remove)."
}

function Invoke-SetPath([switch]$Remove) {
  if ($Remove) {
    Set-UserPath -Remove
    Write-Summary 'Removed from your user PATH. Open a new console.' 'Green'
  } else {
    Initialize-PythonCommands
    Set-UserPath
    Write-Summary 'Added to your user PATH. Open a new console to use it.' 'Green'
    Write-Info 'MSVC itself (cl, INCLUDE, LIB) loads only in the build console.'
    Show-DotnetWarning
  }
}

# ============================================================ VS Code
function Get-VSCodeTool { return ($script:Tools | Where-Object { $_.type -eq 'vscode' } | Select-Object -First 1) }

function Get-VSCodeExe {
  $t = Get-VSCodeTool
  if (-not $t) { return $null }
  $exe = Join-Path (Get-ToolDir $t) (Get-Prop $t 'exe' 'Code.exe')
  if (Test-Path $exe -PathType Leaf) { return $exe }
  return $null
}

function Get-RecentFolder {
  try { if (Test-Path $RecentFile) { $f = (Get-Content -Path $RecentFile -TotalCount 1).Trim(); if ($f -and (Test-Path $f)) { return $f } } } catch { }
  return ''
}

# Writes .vscode\tasks.json and launch.json: Ctrl+Shift+B builds the open file, F5 debugs it.
# Existing files are never overwritten.
function Write-VSCodeFiles([string]$Folder) {
  $dir = Join-Path $Folder '.vscode'
  New-Item -ItemType Directory -Force -Path $dir | Out-Null
  $exeOut = '/Fe:${fileDirname}\\${fileBasenameNoExtension}.exe'
  $objOut = '/Fo:${fileDirname}\\${fileBasenameNoExtension}.obj'
  $tasks = @"
{
  "version": "2.0.0",
  "tasks": [
    {
      "label": "build (cl)",
      "type": "shell",
      "command": "cl",
      "args": ["/nologo", "/EHsc", "/W4", "/Zi", "/std:c++17", "/utf-8", "`${file}", "$exeOut", "$objOut"],
      "options": { "cwd": "`${fileDirname}" },
      "problemMatcher": ["`$msCompile"],
      "group": { "kind": "build", "isDefault": true }
    },
    {
      "label": "build (clang-cl)",
      "type": "shell",
      "command": "clang-cl",
      "args": ["/nologo", "/EHsc", "/W4", "/Zi", "/std:c++17", "/utf-8", "`${file}", "$exeOut", "$objOut"],
      "options": { "cwd": "`${fileDirname}" },
      "problemMatcher": ["`$msCompile"],
      "group": "build"
    }
  ]
}
"@
  $launch = @"
{
  "version": "0.2.0",
  "configurations": [
    {
      "name": "Build and debug the open file",
      "type": "cppvsdbg",
      "request": "launch",
      "program": "`${fileDirname}\\`${fileBasenameNoExtension}.exe",
      "cwd": "`${fileDirname}",
      "console": "integratedTerminal",
      "preLaunchTask": "build (cl)"
    }
  ]
}
"@
  $written = @()
  foreach ($pair in @(@('tasks.json', $tasks), @('launch.json', $launch))) {
    $path = Join-Path $dir $pair[0]
    if (Test-Path $path) { continue }
    [IO.File]::WriteAllText($path, $pair[1].Replace("`r`n", "`n").Replace("`n", "`r`n"))
    $written += $pair[0]
  }
  return $written
}

# Opens VS Code on a folder with the build environment loaded, so cl, clang-cl, cmake and ninja work inside it.
function Open-VSCode([string]$Folder, [switch]$Init) {
  $code = Get-VSCodeExe
  if (-not $code) { throw 'VS Code is not installed. Run: forgekitcc install vscode' }
  if (-not $Folder) { $Folder = (Get-Location).Path }
  if (-not (Test-Path $Folder -PathType Container)) { throw "folder not found: $Folder" }
  $Folder = (Resolve-Path $Folder).Path
  try { Set-Content -Path $RecentFile -Value $Folder -Encoding UTF8 } catch { }
  if ($Init) {
    $w = @(Write-VSCodeFiles $Folder)
    if ($w.Count -gt 0) { Write-Info "Created .vscode\$($w -join ', .vscode\'). Ctrl+Shift+B builds, F5 debugs." }
  }
  try { Import-BuildEnv }
  catch { Write-Warn "VS Code opens without the compiler: $(Get-ShortError $_)" }
  Write-Log 'INFO' "Opening VS Code in $Folder"
  Start-Process -FilePath $code -ArgumentList (Format-Arg $Folder) -WorkingDirectory $Folder
}
