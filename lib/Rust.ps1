# ForgeKitCC - Rust: Cargo configuration for building outside the build console, Visual Studio
# detection, user PATH checks and the Rust part of "verify --full".
#
# "rust enable" writes one managed block into the user's Cargo configuration:
#   [target.x86_64-pc-windows-msvc] linker = <kit link.exe>   so the PATH (and Git's link.exe) no longer matter
#   [env] LIB, INCLUDE, VCINSTALLDIR, ... CC, CXX, AR         so rustc, link.exe and cc-rs build scripts find MSVC
# Cargo applies [env] to build scripts and rustc, which pass it on to cl.exe and link.exe. The values
# don't override variables that already exist (force = false), so inside the build console the
# console wins. Paths use the "current" aliases, so an MSVC update doesn't change the block.

$RustTarget     = 'x86_64-pc-windows-msvc'
$RustBlockStart = '# >>> ForgeKitCC >>> managed by "forgekitcc rust enable|disable"; do not edit by hand'
$RustBlockEnd   = '# <<< ForgeKitCC <<<'

# ============================================================ cargo configuration file
function Get-CargoHome {
  if ($env:CARGO_HOME) { return $env:CARGO_HOME.TrimEnd('\') }
  return (Join-Path $env:USERPROFILE '.cargo')
}

# Cargo reads "config" (no extension) in preference to "config.toml" when both exist.
function Get-CargoConfigPath {
  $ch = Get-CargoHome
  $legacy = Join-Path $ch 'config'
  if (Test-Path -LiteralPath $legacy -PathType Leaf) { return $legacy }
  return (Join-Path $ch 'config.toml')
}

# Removes blank lines at the start and/or end of a list of lines.
function Remove-BlankEdges([string[]]$Lines, [switch]$Start, [switch]$End) {
  $l = @($Lines)
  if ($End)   { while ($l.Count -gt 0 -and $l[-1].Trim() -eq '') { if ($l.Count -eq 1) { $l = @() } else { $l = $l[0..($l.Count - 2)] } } }
  if ($Start) { while ($l.Count -gt 0 -and $l[0].Trim() -eq '')  { if ($l.Count -eq 1) { $l = @() } else { $l = $l[1..($l.Count - 1)] } } }
  return , $l
}

# TOML basic string: backslashes and quotes escaped, so "Windows Kits" and C:\ paths are safe.
function ConvertTo-TomlString([string]$Value) {
  $s = $Value.Replace('\', '\\').Replace('"', '\"')
  return '"' + $s + '"'
}

# The block as it should be for the installed MSVC, or $null when MSVC is missing.
function Get-RustBlockLines {
  $m = Get-MsvcLayout
  if (-not $m -or -not $m.VcVersion -or -not $m.SdkVersion) { return $null }
  $e = Get-MsvcEnv $m
  $vars = Get-CompatVars -MsvcOnly
  $lines = New-Object 'System.Collections.Generic.List[string]'
  $lines.Add($RustBlockStart)
  $lines.Add("# MSVC $($m.VcVersion), Windows SDK $($m.SdkVersion), ForgeKitCC in $Root")
  $lines.Add("[target.$RustTarget]")
  $lines.Add("linker = $(ConvertTo-TomlString $e.Link)")
  $lines.Add('')
  $lines.Add('[env]')
  $lines.Add("LIB = $(ConvertTo-TomlString ($e.Lib -join ';'))")
  $lines.Add("INCLUDE = $(ConvertTo-TomlString ($e.Include -join ';'))")
  foreach ($k in $vars.Keys) { $lines.Add("$k = $(ConvertTo-TomlString $vars[$k])") }
  $lines.Add("CC = $(ConvertTo-TomlString $e.Cl)")
  $lines.Add("CXX = $(ConvertTo-TomlString $e.Cl)")
  $lines.Add("AR = $(ConvertTo-TomlString $e.LibExe)")
  $lines.Add($RustBlockEnd)
  return $lines.ToArray()
}

# Splits a config file into the lines before, inside and after the managed block.
function Split-RustConfig([string[]]$Lines) {
  $start = -1; $end = -1
  for ($i = 0; $i -lt $Lines.Count; $i++) {
    if ($start -lt 0 -and $Lines[$i].StartsWith($RustBlockStart.Substring(0, 18))) { $start = $i; continue }
    if ($start -ge 0 -and $Lines[$i].StartsWith($RustBlockEnd)) { $end = $i; break }
  }
  if ($start -lt 0) { return [pscustomobject]@{ Before = $Lines; Block = @(); After = @(); Found = $false } }
  if ($end -lt 0) { throw "the ForgeKitCC block in the Cargo configuration has no end marker. Fix the file by hand: $(Get-CargoConfigPath)" }
  $before = @(); if ($start -gt 0) { $before = $Lines[0..($start - 1)] }
  $after = @();  if ($end -lt $Lines.Count - 1) { $after = $Lines[($end + 1)..($Lines.Count - 1)] }
  return [pscustomobject]@{ Before = $before; Block = $Lines[$start..$end]; After = $after; Found = $true }
}

# Tables that the block defines. If the user's own lines define them too, TOML would reject the
# file (a table may be defined only once), so "rust enable" refuses instead of writing.
function Get-RustConfigConflicts([string[]]$UserLines) {
  $found = @()
  $target = [regex]::Escape($RustTarget)
  foreach ($l in $UserLines) {
    $s = $l.Trim()
    if ($s -match '^\[\s*env\s*\]') { $found += '[env]' }
    elseif ($s -match "^\[\s*target\s*\.\s*`"?$target`"?\s*\]") { $found += "[target.$RustTarget]" }
    elseif ($s -match '^env\s*\.') { $found += 'env.* keys' }
    elseif ($s -match "^target\s*\.\s*`"?$target`"?\s*\.\s*(linker|rustflags)") { $found += "target.$RustTarget.* keys" }
  }
  return @($found | Select-Object -Unique)
}

function Read-RustConfig {
  $path = Get-CargoConfigPath
  if (-not (Test-Path -LiteralPath $path)) { return [pscustomobject]@{ Path = $path; Exists = $false; Lines = @(); Crlf = $true } }
  $text = [IO.File]::ReadAllText($path)
  $crlf = ($text -match "`r`n") -or ($text -notmatch "`n")
  $lines = @($text -split "`r?`n")
  if ($lines.Count -gt 0 -and $lines[-1] -eq '') { $lines = $lines[0..($lines.Count - 2)] }   # no phantom last line
  return [pscustomobject]@{ Path = $path; Exists = $true; Lines = $lines; Crlf = $crlf }
}

# Writes the file with a backup of the previous content next to it (<name>.forgekitcc-backup).
function Write-RustConfig($Cfg, [string[]]$Lines) {
  $dir = Split-Path $Cfg.Path
  New-Item -ItemType Directory -Force -Path $dir | Out-Null
  if ($Cfg.Exists) { Copy-Item -LiteralPath $Cfg.Path -Destination "$($Cfg.Path).forgekitcc-backup" -Force }
  $nl = "`n"; if ($Cfg.Crlf) { $nl = "`r`n" }
  $text = ''
  if ($Lines.Count -gt 0) { $text = ($Lines -join $nl) + $nl }
  [IO.File]::WriteAllText($Cfg.Path, $text, (New-Object Text.UTF8Encoding $false))
  Write-Log 'INFO' "Cargo configuration written: $($Cfg.Path)"
}

# Folder of the kit that wrote the block ('' when it can't be told).
function Get-RustBlockOwner([string[]]$Block) {
  foreach ($l in $Block) { if ($l -match '^#.*, ForgeKitCC in (.+)$') { return $Matches[1].Trim().TrimEnd('\') } }
  return ''
}

# True when a ForgeKitCC still lives in that folder. It tells a second kit from one that was moved.
function Test-KitFolder([string]$Path) {
  return ([bool]$Path -and (Test-Path -LiteralPath (Join-Path $Path 'forgekitcc.ps1') -PathType Leaf))
}

function Test-RustEnabled {
  $cfg = Read-RustConfig
  if (-not $cfg.Exists) { return $false }
  return (Split-RustConfig $cfg.Lines).Found
}

# ============================================================ enable / disable / status
function Invoke-RustEnable {
  $m = Initialize-MsvcLayout
  if (-not $m -or -not $m.VcVersion) { throw 'MSVC is not installed. Run: forgekitcc update' }
  $block = Get-RustBlockLines
  if (-not $block) { throw 'the Windows SDK is missing. Run: forgekitcc repair msvc' }
  $cfg = Read-RustConfig
  $parts = Split-RustConfig $cfg.Lines
  $conflicts = @(Get-RustConfigConflicts (@($parts.Before) + @($parts.After)))
  if ($conflicts.Count -gt 0) {
    Write-Err "Your Cargo configuration already defines $($conflicts -join ' and '):"
    Write-Err "  $($cfg.Path)"
    Write-Summary 'TOML allows each table only once, so ForgeKitCC cannot add its own. Add these lines to your tables instead:' 'Yellow'
    foreach ($l in $block) { if ($l -notlike '#*') { Write-Summary "  $l" } }
    throw 'Cargo configuration not changed'
  }
  $before = Remove-BlankEdges $parts.Before -End
  $after = Remove-BlankEdges $parts.After -Start
  $new = @()
  if ($before.Count -gt 0) { $new += $before; $new += '' }
  $new += $block
  if ($after.Count -gt 0) { $new += ''; $new += $after }
  if ($parts.Found -and (@($parts.Block) -join "`n") -eq ($block -join "`n")) {
    Write-Summary "Already enabled: $($cfg.Path)" 'Green'
  } else {
    Write-RustConfig $cfg $new
    $verb = 'enabled'; if ($parts.Found) { $verb = 'updated' }
    Write-Summary "Rust outside the console $verb. cargo now uses the ForgeKitCC MSVC from any terminal." 'Green'
    Write-Info "  Written to $($cfg.Path)"
    if ($cfg.Exists) { Write-Info "  Previous content saved as $(Split-Path $cfg.Path -Leaf).forgekitcc-backup" }
  }
  if (-not $m.Links) { Write-Warn 'This drive has no junction support: the block is regenerated after each MSVC update.' }
  Show-PathAndVsWarnings
}

function Invoke-RustDisable {
  $cfg = Read-RustConfig
  if (-not $cfg.Exists) { Write-Summary 'Nothing to do: there is no Cargo configuration.' 'Green'; return }
  $parts = Split-RustConfig $cfg.Lines
  if (-not $parts.Found) { Write-Summary "Nothing to do: the ForgeKitCC block is not in $($cfg.Path)." 'Green'; return }
  $new = Remove-BlankEdges $parts.Before -End
  $after = Remove-BlankEdges $parts.After -Start
  if ($after.Count -gt 0) { if ($new.Count -gt 0) { $new += '' }; $new += $after }
  Write-RustConfig $cfg $new
  Write-Summary "Rust outside the console disabled. Only the ForgeKitCC block was removed from $($cfg.Path)." 'Green'
}

# Rewrites the block when it no longer matches the installed MSVC (kit moved, MSVC updated on a
# drive without aliases). Does nothing when "rust enable" was never run. Never throws.
# The block of another kit is left alone: only "rust enable" takes it over. $MovedFrom is this kit's
# previous folder; if a kit is still there, this one is a copy and not a move.
function Sync-RustConfig([switch]$Quiet, [string]$MovedFrom = '') {
  try {
    $cfg = Read-RustConfig
    if (-not $cfg.Exists) { return }
    $parts = Split-RustConfig $cfg.Lines
    if (-not $parts.Found) { return }
    $owner = Get-RustBlockOwner $parts.Block
    if ($owner -ine $Root -and -not ($MovedFrom -and $owner -ieq $MovedFrom -and -not (Test-KitFolder $owner))) {
      Write-Log 'INFO' "The Cargo configuration belongs to the kit in '$owner'; not changed."
      return
    }
    $block = Get-RustBlockLines
    if (-not $block) { return }
    if ((@($parts.Block) -join "`n") -eq ($block -join "`n")) { return }
    $new = @($parts.Before) + @($block) + @($parts.After)
    Write-RustConfig $cfg $new
    if (-not $Quiet) { Write-Info "Cargo configuration updated for the new MSVC paths: $($cfg.Path)" }
    else { Write-Log 'INFO' 'Cargo configuration regenerated.' }
  } catch { Write-Log 'WARN' "Sync-RustConfig: $($_.Exception.Message)" }
}

function Get-RustTools {
  $r = [ordered]@{ rustc = ''; cargo = '' }
  foreach ($n in 'rustc', 'cargo') {
    $c = Get-Command "$n.exe" -ErrorAction SilentlyContinue
    if ($c) { $r[$n] = $c.Source; continue }
    $p = Join-Path (Get-CargoHome) "bin\$n.exe"
    if (Test-Path -LiteralPath $p) { $r[$n] = $p }
  }
  return $r
}

# Visual Studio installs seen by vswhere (what rustup-init, node-gyp and similar tools find).
function Get-VisualStudioInstalls {
  $list = @()
  foreach ($pf in @(${env:ProgramFiles(x86)}, $env:ProgramFiles)) {
    if (-not $pf) { continue }
    $vswhere = Join-Path $pf 'Microsoft Visual Studio\Installer\vswhere.exe'
    if (-not (Test-Path -LiteralPath $vswhere)) { continue }
    try {
      $json = & $vswhere -all -products '*' -format json -utf8 2>$null | Out-String
      foreach ($i in (ConvertFrom-Json $json)) {
        $list += [pscustomobject]@{ Name = [string](Get-Prop $i 'displayName' 'Visual Studio'); Version = [string](Get-Prop $i 'installationVersion' ''); Path = [string](Get-Prop $i 'installationPath' '') }
      }
    } catch { }
    break
  }
  return $list
}

function Invoke-RustStatus {
  $m = Get-MsvcLayout
  $cfg = Read-RustConfig
  $enabled = $false; $block = @()
  if ($cfg.Exists) { $p = Split-RustConfig $cfg.Lines; $enabled = $p.Found; $block = @($p.Block) }
  $tools = Get-RustTools
  Write-Summary "Cargo home:     $(Get-CargoHome)"
  Write-Summary "Configuration:  $($cfg.Path)$(if (-not $cfg.Exists) { '  (does not exist)' })"
  if ($tools.cargo) { Write-Summary "cargo:          $($tools.cargo)" } else { Write-Summary 'cargo:          not found (install rustup; see GUIDE.md)' 'Yellow' }
  if (-not $m -or -not $m.VcVersion) { Write-Summary 'MSVC:           not installed' 'Red'; return $false }
  $mode = 'current aliases'; if (-not $m.Links) { $mode = 'versioned paths (no junction support on this drive)' }
  Write-Summary "MSVC:           $($m.VcVersion), SDK $($m.SdkVersion), paths: $mode"
  if (-not $enabled) {
    Write-Summary 'Rust outside the console: DISABLED. Builds work in the build console and with "forgekitcc run"; enable with: forgekitcc rust enable' 'Yellow'
  } else {
    $missing = @()
    foreach ($l in $block) {
      if ($l -match '^\s*(linker|CC|CXX|AR|LIB|INCLUDE)\s*=\s*"(.*)"\s*$') {
        $val = $Matches[2].Replace('\"', '"').Replace('\\', '\')
        foreach ($p in ($val -split ';')) { if ($p -and -not (Test-Path -LiteralPath $p)) { $missing += $p } }
      }
    }
    $desired = Get-RustBlockLines
    $stale = ($desired -and (($block -join "`n") -ne ($desired -join "`n")))
    $owner = Get-RustBlockOwner $block
    if ($missing.Count -eq 0 -and $owner -and $owner -ine $Root) {
      Write-Summary "Rust outside the console: ENABLED by another kit: $owner. cargo uses that one. To use this one: forgekitcc rust enable" 'Yellow'
    } elseif ($missing.Count -eq 0 -and -not $stale) {
      Write-Summary 'Rust outside the console: ENABLED, all paths exist.' 'Green'
    } elseif ($missing.Count -gt 0) {
      Write-Summary "Rust outside the console: ENABLED, but $($missing.Count) path(s) in the block no longer exist. Run: forgekitcc rust enable" 'Red'
      $missing | Select-Object -Unique -First 5 | ForEach-Object { Write-Summary "  missing: $_" 'DarkGray' }
    } else {
      Write-Summary 'Rust outside the console: ENABLED, but the block is out of date. Run: forgekitcc rust enable' 'Yellow'
    }
    Write-Detail "  linker: $(($block | Where-Object { $_ -like 'linker =*' }) -join '')"
  }
  Show-PathAndVsWarnings
  if (Test-Path -LiteralPath 'C:\Program Files\Git\usr\bin\link.exe') {
    Write-Detail '  Git Bash has its own link.exe (C:\Program Files\Git\usr\bin). It does not matter when rust is enabled: cargo uses the linker path above.'
  }
  return $true
}

# ============================================================ user PATH checks
# Kit entries that contain a version number (they break on the next MSVC update) or that no longer
# exist (an update, a move or a removed tool). Entries that are not ours are never touched.
function Get-UserPathIssues {
  $issues = @()
  $m = Get-MsvcLayout
  $key = Get-Item 'HKCU:\Environment'
  $current = [string]$key.GetValue('Path', '', 'DoNotExpandEnvironmentNames')
  $oldRoot = ([string]$key.GetValue('FORGEKITCC_ROOT', '')).TrimEnd('\')
  if ($oldRoot -ieq $Root -or (Test-KitFolder $oldRoot)) { $oldRoot = '' }   # still there: another kit, not a move
  $versioned = '\\msvc\\(VC\\Tools\\MSVC|Windows Kits\\10\\(bin|Include|Lib))\\(\d+(\.\d+)+)(\\|$)'
  $expected = @(Get-OurDirs)   # what "path add" writes; a missing one of these is not an issue
  foreach ($e in ($current -split ';')) {
    if (-not $e) { continue }
    $expanded = [Environment]::ExpandEnvironmentVariables($e)
    if ($expected -contains $expanded) { continue }
    $ours = Test-OurDir $expanded
    $moved = $false
    if (-not $ours -and $oldRoot -and ($expanded.TrimEnd('\') -ieq $oldRoot -or $expanded.StartsWith("$oldRoot\", [StringComparison]::OrdinalIgnoreCase))) { $ours = $true; $moved = $true }
    if (-not $ours) { continue }
    $new = $expanded
    if ($moved) { $new = $Root + $expanded.Substring($oldRoot.Length) }
    $reason = ''
    if ($new -match $versioned) {
      $reason = 'contains a version number'
      if ($m -and $m.Links) { $new = $new -replace $versioned, "\msvc\`$1\$MsvcAlias`$5" }
      elseif ($m -and $m.VcVersion) {
        $ver = $m.VcVersion; if ($new -match '\\Windows Kits\\') { $ver = $m.SdkVersion }
        $new = $new -replace $versioned, "\msvc\`$1\$ver`$5"
      }
    }
    if ($moved) { $reason = 'points to the old folder' }
    $exists = Test-Path -LiteralPath $expanded
    if (-not $exists -and -not $reason) { $reason = 'does not exist' }
    if ($exists -and ($new -ieq $expanded)) { continue }   # valid, and no better path to offer yet
    if (-not $reason) { continue }
    $replacement = ''
    if ($new -ne $expanded -and (Test-Path -LiteralPath $new)) { $replacement = $new }
    $issues += [pscustomobject]@{ Entry = $e; Reason = $reason; Replacement = $replacement }
  }
  return $issues
}

function Show-UserPathIssues($Issues) {
  Write-Warn "Your user PATH has $($Issues.Count) ForgeKitCC entr$(if ($Issues.Count -eq 1) { 'y' } else { 'ies' }) to fix:"
  foreach ($i in $Issues) {
    $fix = 'remove'; if ($i.Replacement) { $fix = "-> $($i.Replacement)" }
    Write-Warn "  $($i.Entry)  ($($i.Reason); $fix)"
  }
  Write-Summary '  Run: forgekitcc path fix   (replaces them with the current paths, or removes them)' 'Yellow'
}

# Applies the fixes above. Only ForgeKitCC entries change; the rest of the PATH stays as it is.
function Invoke-PathFix {
  $issues = @(Get-UserPathIssues)
  if ($issues.Count -eq 0) { Write-Summary 'Your user PATH has nothing to fix.' 'Green'; return }
  $key = Get-Item 'HKCU:\Environment'
  $current = [string]$key.GetValue('Path', '', 'DoNotExpandEnvironmentNames')
  $out = @(); $replaced = 0; $removed = 0
  foreach ($e in ($current -split ';')) {
    if (-not $e) { continue }
    $i = $issues | Where-Object { $_.Entry -eq $e } | Select-Object -First 1
    if (-not $i) { $out += $e; continue }
    if ($i.Replacement) { if ($out -notcontains $i.Replacement) { $out += $i.Replacement }; $replaced++; Write-Info "  $e  ->  $($i.Replacement)" }
    else { $removed++; Write-Info "  removed  $e" }
  }
  New-ItemProperty -Path 'HKCU:\Environment' -Name 'Path' -Value ($out -join ';') -PropertyType ExpandString -Force | Out-Null
  [Environment]::SetEnvironmentVariable('FORGEKITCC_ROOT', $Root, 'User')   # also tells Windows the environment changed
  Write-Log 'INFO' "User PATH fixed: $replaced replaced, $removed removed."
  Write-Summary "User PATH fixed: $replaced replaced, $removed removed. Open a new console." 'Green'
}

# ============================================================ verify --full: Rust
# Builds two test programs twice: with the console environment (what the build console and
# "forgekitcc run" give) and in a clean environment that has only the Cargo configuration block
# (what "rust enable" gives). Nothing is downloaded: the project has no crates.io dependencies and
# its build.rs calls cl and lib directly. Skipped when rustc or cargo are not installed.
function Write-RustTestProject([string]$Dir) {
  New-Item -ItemType Directory -Force -Path (Join-Path $Dir 'fkcc_test\src'), (Join-Path $Dir 'fkcc_test\csrc') | Out-Null
  Set-Content -Path (Join-Path $Dir 'hello.rs') -Encoding ASCII -Value @('fn main() { println!("hello from rust"); }')
  Set-Content -Path (Join-Path $Dir 'fkcc_test\Cargo.toml') -Encoding ASCII -Value @(
    '[package]', 'name = "fkcc_test"', 'version = "0.1.0"', 'edition = "2021"', 'build = "build.rs"', '', '[dependencies]')
  Set-Content -Path (Join-Path $Dir 'fkcc_test\csrc\add.c') -Encoding ASCII -Value @('int fkcc_add(int a, int b) { return a + b; }')
  Set-Content -Path (Join-Path $Dir 'fkcc_test\src\main.rs') -Encoding ASCII -Value @(
    'extern "C" { fn fkcc_add(a: i32, b: i32) -> i32; }',
    'fn main() { let r = unsafe { fkcc_add(2, 3) }; println!("add(2,3)={}", r); }')
  # Embedded by the linker, which runs mt.exe and rc.exe for it.
  Set-Content -Path (Join-Path $Dir 'fkcc_test\app.manifest') -Encoding ASCII -Value @(
    '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>',
    '<assembly xmlns="urn:schemas-microsoft-com:asm.v1" manifestVersion="1.0">',
    '<assemblyIdentity type="win32" name="fkcc_test" version="1.0.0.0"/></assembly>')
  # Compiles add.c with cl and lib taken from CC/AR (as cc-rs does) or from PATH, and records which ones it used.
  Set-Content -Path (Join-Path $Dir 'fkcc_test\build.rs') -Encoding ASCII -Value @(
    'use std::{env, path::{Path, PathBuf}, process::Command};',
    'fn resolve(name: &str) -> String {',
    '    if Path::new(name).components().count() > 1 { return name.to_string(); }',
    '    for dir in env::split_paths(&env::var_os("PATH").unwrap_or_default()) {',
    '        for cand in [dir.join(name), dir.join(format!("{}.exe", name))] { if cand.is_file() { return cand.display().to_string(); } }',
    '    }',
    '    name.to_string()',
    '}',
    'fn main() {',
    '    let out = PathBuf::from(env::var("OUT_DIR").unwrap());',
    '    let cc = resolve(&env::var("CC").unwrap_or_else(|_| "cl".to_string()));',
    '    let ar = resolve(&env::var("AR").unwrap_or_else(|_| "lib".to_string()));',
    '    let obj = out.join("add.obj");',
    '    let st = Command::new(&cc).args(["/nologo", "/c", "csrc/add.c"]).arg(format!("/Fo{}", obj.display())).status().expect("cannot run cl");',
    '    assert!(st.success(), "cl failed");',
    '    let st = Command::new(&ar).arg("/nologo").arg(format!("/OUT:{}", out.join("add.lib").display())).arg(&obj).status().expect("cannot run lib");',
    '    assert!(st.success(), "lib failed");',
    '    if let Ok(p) = env::var("FKCC_TOOLS_OUT") { std::fs::write(p, format!("CC={}\nAR={}\n", cc, ar)).unwrap(); }',
    '    println!("cargo:rustc-link-search=native={}", out.display());',
    '    println!("cargo:rustc-link-lib=static=add");',
    '    let manifest = PathBuf::from(env::var("CARGO_MANIFEST_DIR").unwrap()).join("app.manifest");',
    '    println!("cargo:rustc-link-arg-bins=/MANIFEST:EMBED");',
    '    println!("cargo:rustc-link-arg-bins=/MANIFESTINPUT:{}", manifest.display());',
    '    println!("cargo:rerun-if-changed=csrc/add.c");',
    '}')
}

# Runs a program with exactly the given environment (nothing inherited). Returns code and output.
function Invoke-CleanProcess([string]$Exe, [string[]]$ArgList, [hashtable]$Environment, [string]$WorkDir) {
  $psi = New-Object Diagnostics.ProcessStartInfo
  $psi.FileName = $Exe
  $psi.Arguments = ($ArgList | ForEach-Object { Format-Arg $_ }) -join ' '
  $psi.WorkingDirectory = $WorkDir
  $psi.UseShellExecute = $false
  $psi.RedirectStandardOutput = $true
  $psi.RedirectStandardError = $true
  $psi.CreateNoWindow = $true
  $psi.EnvironmentVariables.Clear()
  foreach ($k in $Environment.Keys) { $psi.EnvironmentVariables[$k] = [string]$Environment[$k] }
  Write-Log 'CMD' "(clean env) $Exe $($psi.Arguments)"
  $p = [Diagnostics.Process]::Start($psi)
  $out = $p.StandardOutput.ReadToEndAsync()
  $err = $p.StandardError.ReadToEndAsync()
  $p.WaitForExit()
  $lines = @((($out.Result + "`n" + $err.Result) -split "`r?`n") | Where-Object { $_ })
  $script:LastOutput = $lines
  if ($lines.Count -gt 0) { Write-Log 'OUT' ($lines -join "`n") }
  return [pscustomobject]@{ Code = $p.ExitCode; Output = $lines }
}

function Test-KitPath([string]$Path) { return (($Path -replace '"', '').TrimEnd('\').StartsWith("$Root\", [StringComparison]::OrdinalIgnoreCase)) }

function Invoke-RustTestBuild {
  $tools = Get-RustTools
  if (-not $tools.rustc -or -not $tools.cargo) { Write-Status ' rust     skipped: rustc and cargo are not installed (see GUIDE.md, Rust)' 'DarkGray' -Final; return $true }
  $m = Get-MsvcLayout
  $e = Get-MsvcEnv $m
  $block = Get-RustBlockLines
  if (-not $e -or -not $block) { Write-Status ' rust     skipped: MSVC or the Windows SDK is missing' 'Yellow' -Final; return $false }
  $dir = Join-Path $Root '_tmp_rusttest'
  Reset-Dir $dir
  Write-RustTestProject $dir
  $proj = Join-Path $dir 'fkcc_test'
  $manifest = Join-Path $proj 'Cargo.toml'
  $ok = $true
  $cargoBin = Split-Path $tools.cargo

  # --- 1. console environment: cargo, rustc and the linker come from PATH and the console variables
  $label = ' rust    '
  $savedHome = $env:CARGO_HOME; $savedTools = $env:FKCC_TOOLS_OUT
  try {
    Import-BuildEnv
    $env:CARGO_HOME = Join-Path $dir 'cargo-home-console'   # empty: no user configuration involved
    New-Item -ItemType Directory -Force -Path $env:CARGO_HOME | Out-Null
    $env:FKCC_TOOLS_OUT = Join-Path $dir 'tools-console.txt'
    Write-Status "$label  rustc hello.rs (console environment)"
    Invoke-Capture $tools.rustc @((Join-Path $dir 'hello.rs'), '-o', (Join-Path $dir 'hello.exe')) | Out-Null
    $run = Invoke-Capture (Join-Path $dir 'hello.exe')
    if (($run -join '') -notmatch 'hello from rust') { throw 'hello.exe gave a wrong result' }
    Write-Status "$label  cargo build with C code (console environment)"
    $target = Join-Path $dir 'target-console'
    Invoke-Capture $tools.cargo @('build', '-q', '--manifest-path', $manifest, '--target-dir', $target) | Out-Null
    $run = Invoke-Capture (Join-Path $target 'debug\fkcc_test.exe')
    if (($run -join '') -notmatch 'add\(2,3\)=5') { throw 'fkcc_test.exe gave a wrong result' }
    $used = Get-Content -Path $env:FKCC_TOOLS_OUT
    foreach ($l in $used) { if ($l -match '^(CC|AR)=(.*)$' -and -not (Test-KitPath $Matches[2])) { throw "$($Matches[1]) was not the ForgeKitCC one: $($Matches[2])" } }
    Write-Status "$label  console environment ok  (rustc, cargo, cl, lib)" 'Green' -Final
  } catch {
    $ok = $false
    Write-Status "$label  console environment FAILED: $(Get-ShortError $_)" 'Red' -Final
    $script:LastOutput | Select-Object -Last 8 | ForEach-Object { Write-Detail "      $_" }
  } finally {
    $env:CARGO_HOME = $savedHome; $env:FKCC_TOOLS_OUT = $savedTools
  }

  # --- 2. clean environment: no console variables, no kit folders on PATH, Git's link.exe first
  #        when it exists, and a Cargo home that holds only the block written by "rust enable".
  $label = ' rust    '
  try {
    $cleanHome = Join-Path $dir 'cargo-home-clean'
    New-Item -ItemType Directory -Force -Path $cleanHome | Out-Null
    [IO.File]::WriteAllText((Join-Path $cleanHome 'config.toml'), (($block -join "`r`n") + "`r`n"), (New-Object Text.UTF8Encoding $false))
    $path = @()
    $gitBin = 'C:\Program Files\Git\usr\bin'
    if (Test-Path -LiteralPath (Join-Path $gitBin 'link.exe')) { $path += $gitBin }
    $path += @((Join-Path $env:SystemRoot 'system32'), $env:SystemRoot, $cargoBin)
    $rustupHome = $env:RUSTUP_HOME
    if (-not $rustupHome) { $rustupHome = Join-Path $env:USERPROFILE '.rustup' }
    $clean = @{
      SystemRoot = $env:SystemRoot; SystemDrive = $env:SystemDrive; windir = $env:SystemRoot; ComSpec = $env:ComSpec
      TEMP = $env:TEMP; TMP = $env:TMP; USERPROFILE = $env:USERPROFILE; HOMEDRIVE = $env:HOMEDRIVE; HOMEPATH = $env:HOMEPATH
      APPDATA = $env:APPDATA; LOCALAPPDATA = $env:LOCALAPPDATA; ProgramData = $env:ProgramData; USERNAME = $env:USERNAME
      PATH = ($path -join ';'); CARGO_HOME = $cleanHome; RUSTUP_HOME = $rustupHome
      FKCC_TOOLS_OUT = (Join-Path $dir 'tools-clean.txt'); CARGO_TERM_COLOR = 'never'
    }
    Write-Status "$label  cargo build with C code (clean environment, Cargo configuration only)"
    $target = Join-Path $dir 'target-clean'
    $r = Invoke-CleanProcess $tools.cargo @('build', '-q', '--manifest-path', $manifest, '--target-dir', $target) $clean $proj
    if ($r.Code -ne 0) { throw "cargo build failed (exit code $($r.Code))" }
    $r = Invoke-CleanProcess (Join-Path $target 'debug\fkcc_test.exe') @() $clean $proj
    if ($r.Code -ne 0 -or ($r.Output -join '') -notmatch 'add\(2,3\)=5') { throw 'fkcc_test.exe gave a wrong result' }
    $used = Get-Content -Path $clean.FKCC_TOOLS_OUT
    foreach ($l in $used) { if ($l -match '^(CC|AR)=(.*)$' -and -not (Test-KitPath $Matches[2])) { throw "$($Matches[1]) was not the ForgeKitCC one: $($Matches[2])" } }
    Write-Status "$label  checking which linker cargo used"
    $r = Invoke-CleanProcess $tools.cargo @('rustc', '-q', '--manifest-path', $manifest, '--target-dir', $target, '--bin', 'fkcc_test', '--', '--print', 'link-args') $clean $proj
    if ($r.Code -ne 0) { throw "cargo rustc --print link-args failed (exit code $($r.Code))" }
    $linkLine = ($r.Output | Where-Object { $_ -match 'link\.exe' } | Select-Object -First 1)
    $want = ($e.Link -replace '\\', '')
    if (-not $linkLine -or (($linkLine -replace '\\', '') -notmatch [regex]::Escape($want))) { throw "cargo did not use the ForgeKitCC linker: $linkLine" }
    Write-Status "$label  clean environment ok  (cargo used the ForgeKitCC link.exe, cl and lib)" 'Green' -Final
  } catch {
    $ok = $false
    Write-Status "$label  clean environment FAILED: $(Get-ShortError $_)" 'Red' -Final
    $script:LastOutput | Select-Object -Last 8 | ForEach-Object { Write-Detail "      $_" }
    if (-not (Test-RustEnabled)) { Write-Detail '      This is what "forgekitcc rust enable" would give; the block was written to a temporary Cargo home for the test.' }
  }
  Remove-Dir $dir
  if (-not $ok) { $h = Get-LogHint; if ($h) { Write-Summary "      $h" } }
  return $ok
}

# Offer shown by status and verify. Interactive consoles can accept on the spot.
function Show-PathAndVsWarnings {
  $issues = @(Get-UserPathIssues)
  if ($issues.Count -gt 0) {
    Show-UserPathIssues $issues
    if ($script:Interactive -and $script:Verbosity -gt 0 -and -not [Console]::IsInputRedirected) {
      Write-Host ' Fix them now? [y/N] ' -NoNewline -ForegroundColor Yellow
      $a = ([string][Console]::ReadKey($true).KeyChar).ToLower()
      Write-Host $a
      if ($a -eq 'y') { Invoke-PathFix }
    }
  }
  Show-DotnetWarning
  foreach ($vs in (Get-VisualStudioInstalls)) {
    Write-Warn "Visual Studio is installed: $($vs.Name) $($vs.Version) at $($vs.Path)."
    Write-Warn '  Tools that search with vswhere (rustup-init, node-gyp) use it. The build console, "forgekitcc run" and "rust enable" use the ForgeKitCC MSVC.'
  }
}
