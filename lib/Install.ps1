# ForgeKitCC - Install: downloads, extraction, MSVC, manifests, update, verify and repair.

$GlobalExcludes = @('*\__pycache__\*', '*.pyc')

# ============================================================ extraction
function Expand-Download([string]$File, [string]$Dest) {
  if ($File -match '\.tar\.(xz|gz|bz2)$') {
    $helper = Join-Path $DownloadDir 'extract_tar.py'
    Set-Content -Path $helper -Encoding ASCII -Value @(
      'import sys, tarfile',
      'with tarfile.open(sys.argv[1]) as t:',
      '    kw = {"filter": "data"} if hasattr(tarfile, "data_filter") else {}',
      '    t.extractall(sys.argv[2], **kw)'
    )
    Invoke-Capture (Get-ToolPython) @('-I', $helper, $File, $Dest) | Out-Null
  } else {
    Invoke-Capture 'tar.exe' @('-xf', $File, '-C', $Dest) | Out-Null
  }
}

# ============================================================ manifests (file list + size + SHA-256)
function Get-ManifestPath($t) { return (Join-Path $ManifestDir "$($t.name).tsv") }

function Get-Excludes($t) { return @($GlobalExcludes + @(Get-Prop $t 'verifyExclude' @())) }

# Disk space used by a tool, or $null when its folder doesn't exist. Sums the manifest sizes
# (fast, no disk walk). Tools with verifyExclude (pip packages) or without a manifest are
# measured on disk so the number matches reality.
function Get-ToolSize($t) {
  $dir = Get-ToolDir $t
  if (-not (Test-Path $dir)) { return $null }
  $path = Get-ManifestPath $t
  if ((Test-Path $path) -and @(Get-Prop $t 'verifyExclude' @()).Count -eq 0) {
    [long]$sum = 0
    foreach ($line in [IO.File]::ReadLines($path)) {
      if (-not $line -or $line.StartsWith('#')) { continue }
      [long]$n = 0
      if ([long]::TryParse($line.Substring(0, [Math]::Max(0, $line.IndexOf("`t"))), [ref]$n)) { $sum += $n }
    }
    return $sum
  }
  return (Get-FolderBytes $dir)
}

function Test-Excluded([string]$Rel, [string[]]$Patterns) {
  foreach ($p in $Patterns) { if ($Rel -like $p -or "\$Rel" -like $p) { return $true } }
  return $false
}

function Get-FileSha256([string]$Path, $Algorithm) {
  $fs = [IO.File]::Open($Path, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::ReadWrite)
  try { return ([BitConverter]::ToString($Algorithm.ComputeHash($fs))).Replace('-', '') }
  finally { $fs.Dispose() }
}

# The "current" aliases in msvc\ are skipped, so no file is listed or counted twice.
function Get-ToolFiles($t) {
  $dir = (Get-ToolDir $t).TrimEnd('\', '/')
  $excludes = Get-Excludes $t
  $result = New-Object 'System.Collections.Generic.List[object]'
  foreach ($f in (Get-TreeFiles $dir)) {
    $rel = $f.FullName.Substring($dir.Length + 1)
    if (-not (Test-Excluded $rel $excludes)) { $result.Add([pscustomobject]@{ Rel = $rel; File = $f }) }
  }
  return , $result
}

function Write-Manifest($t, [string]$Version, [string]$Label) {
  New-Item -ItemType Directory -Force -Path $ManifestDir | Out-Null
  $files = Get-ToolFiles $t
  $sha = [Security.Cryptography.SHA256]::Create()
  $lines = New-Object 'System.Collections.Generic.List[string]'
  $lines.Add("# $($t.name)`t$Version`t$((Get-Date).ToString('s'))")
  $i = 0
  foreach ($x in $files) {
    $i++
    if ($i % 250 -eq 0) { Write-Status ("{0}  verifying  {1}/{2} files" -f $Label, $i, $files.Count) }
    $lines.Add("$($x.File.Length)`t$(Get-FileSha256 $x.File.FullName $sha)`t$($x.Rel)")
  }
  $sha.Dispose()
  [IO.File]::WriteAllLines((Get-ManifestPath $t), $lines)
  Write-Log 'INFO' "Manifest for $($t.name): $($files.Count) files."
}

# Returns $null when there is no manifest, otherwise counts of missing and changed files.
function Test-Manifest($t, [switch]$Full, [string]$Label) {
  $path = Get-ManifestPath $t
  if (-not (Test-Path $path)) { return $null }
  $entries = @(Get-Content -Path $path -Encoding UTF8 | Where-Object { $_ -and -not $_.StartsWith('#') })
  $actual = @{}
  foreach ($x in (Get-ToolFiles $t)) { $actual[$x.Rel] = $x.File }
  $missing = 0; $changed = 0; $i = 0
  $sha = $null
  if ($Full) { $sha = [Security.Cryptography.SHA256]::Create() }
  foreach ($e in $entries) {
    $i++
    if ($i % 250 -eq 0) { Write-Status ("{0}  checking  {1}/{2} files" -f $Label, $i, $entries.Count) }
    $parts = $e -split "`t", 3
    if ($parts.Count -lt 3) { continue }
    $f = $actual[$parts[2]]
    if (-not $f) { $missing++; Write-Log 'VERIFY' "missing: $($t.dir)\$($parts[2])"; continue }
    if ($f.Length -ne [long]$parts[0]) { $changed++; Write-Log 'VERIFY' "size changed: $($t.dir)\$($parts[2])"; continue }
    if ($Full -and (Get-FileSha256 $f.FullName $sha) -ne $parts[1]) { $changed++; Write-Log 'VERIFY' "content changed: $($t.dir)\$($parts[2])" }
  }
  if ($sha) { $sha.Dispose() }
  return [pscustomobject]@{ Total = $entries.Count; Missing = $missing; Changed = $changed }
}

# ============================================================ installers
function Install-Archive($t, $Latest, [string]$Label) {
  $dest = Get-ToolDir $t
  $file = Join-Path $DownloadDir $Latest.File
  $work = Join-Path $Root ('_tmp_' + $t.name)

  Save-Download $Latest.Url $file $Latest.Size $Latest.Sha256 $Label

  Write-Status "$Label  extracting"
  Reset-Dir $work
  Expand-Download $file $work

  $subdir = [string](Get-Prop $t 'subdir' '')
  $src = $work
  if ($subdir -eq '*') {
    $top = @(Get-ChildItem $work -Directory)
    if ($top.Count -ne 1) { throw "unexpected layout inside $($Latest.File)" }
    $src = $top[0].FullName
  } elseif ($subdir) {
    $src = Join-Path $work $subdir
    if (-not (Test-Path $src)) { throw "folder '$subdir' not found inside $($Latest.File)" }
  } else {
    # Some archives wrap everything in one folder; use it when the program is not at the top.
    $exe = [string](Get-Prop $t 'exe' '')
    $top = @(Get-ChildItem $work -Force)
    if ($exe -and -not (Test-Path (Join-Path $work $exe)) -and $top.Count -eq 1 -and $top[0].PSIsContainer) { $src = $top[0].FullName }
  }

  # Python: remember the pip packages so they can be reinstalled in the new version.
  $isPython = ($t.type -eq 'nuget' -and (Get-Prop $t 'package') -eq 'python')
  $requirements = $null
  if ($isPython) {
    $oldPy = Join-Path $dest (Get-Prop $t 'exe' 'python.exe')
    if (Test-Path $oldPy) {
      $requirements = Join-Path $DownloadDir 'pip-packages.txt'
      try {
        Invoke-Capture $oldPy @('-m', 'pip', 'freeze', '--disable-pip-version-check') |
          Where-Object { $_ -match '==| @ ' } | Set-Content -Path $requirements -Encoding ASCII
      } catch { $requirements = $null }
    }
  }

  # Folders listed in "keep" (VS Code settings and extensions) move to the new version.
  $kept = @()
  foreach ($k in @(Get-Prop $t 'keep' @())) {
    $old = Join-Path $dest $k
    if ((Test-Path $old) -and -not (Test-Path (Join-Path $src $k))) { Move-Item $old (Join-Path $src $k); $kept += $k }
  }

  Write-Status "$Label  installing"
  try { Replace-Dir $src $dest }
  catch {
    foreach ($k in $kept) { if (Test-Path (Join-Path $src $k)) { Move-Item (Join-Path $src $k) (Join-Path $dest $k) -ErrorAction SilentlyContinue } }
    throw
  }
  Remove-Dir $work
  Remove-Item $file -Force -ErrorAction SilentlyContinue

  Write-Manifest $t "$($Latest.Version)" $Label

  if ($t.type -eq 'vscode') { Initialize-VSCode $t $Label }

  if ($isPython) {
    $py = Join-Path $dest (Get-Prop $t 'exe' 'python.exe')
    Write-Status "$Label  setting up pip"
    Invoke-Capture $py @('-m', 'ensurepip', '--upgrade') | Out-Null
    if ($requirements -and (Test-Path $requirements) -and (Get-Item $requirements).Length -gt 0) {
      Write-Status "$Label  reinstalling pip packages"
      try { Invoke-Capture $py @('-m', 'pip', 'install', '--disable-pip-version-check', '-r', $requirements) | Out-Null }
      catch { Write-Log 'WARN' 'Some pip packages could not be reinstalled.'; $script:Notes += "Some pip packages could not be reinstalled. $(Get-LogHint)" }
    }
  }
}

# VS Code in portable mode: settings and extensions live in vscode\data, nothing goes to AppData.
function Initialize-VSCode($t, [string]$Label) {
  $dir = Get-ToolDir $t
  $userDir = Join-Path $dir 'data\user-data\User'
  New-Item -ItemType Directory -Force -Path $userDir, (Join-Path $dir 'data\tmp') | Out-Null
  $settings = Join-Path $userDir 'settings.json'
  if (-not (Test-Path $settings)) {
    # ForgeKitCC installs the updates, so VS Code should not offer its own.
    Set-Content -Path $settings -Encoding UTF8 -Value @('{', '  "update.mode": "none"', '}')
  }
  $cli = Join-Path $dir 'bin\code.cmd'
  $extDir = Join-Path $dir 'data\extensions'
  foreach ($ext in @(Get-Prop $t 'extensions' @())) {
    if (Get-ChildItem $extDir -Directory -Filter "$ext-*" -ErrorAction SilentlyContinue) { continue }
    Write-Status "$Label  adding extension $ext"
    try { Invoke-Capture 'cmd.exe' @('/d', '/c', $cli, '--install-extension', $ext, '--force') | Out-Null }
    catch {
      Write-Log 'WARN' "Extension $ext was not installed."
      $script:Notes += "VS Code: the extension $ext could not be installed. Add it from VS Code (Extensions)."
    }
  }
}

function Confirm-MsvcLicense {
  if ($script:AcceptLicense) { return }
  Close-StatusLine
  Write-Host ''
  Write-Host '  MSVC needs the Visual Studio Build Tools license to be accepted:'
  Write-Host '  https://visualstudio.microsoft.com/license-terms/' -ForegroundColor Cyan
  $a = Read-Host '  Accept the license? [y/N]'
  if ($a -notmatch '^(y|yes)$') { throw 'license not accepted' }
  Write-Log 'INFO' 'Visual Studio Build Tools license accepted by the user.'
  $script:AcceptLicense = $true
}

# ============================================================ MSVC layout
# Real folders keep the names portable-msvc.py gives them (VC\Tools\MSVC\<version>, Windows Kits\10\
# bin|Include|Lib\<SDK version>): tools such as clang-cl /winsysroot pick the highest version by name.
# Next to them, "current" junctions point to the active version, so paths written outside the kit
# (user PATH, Cargo configuration) never contain a version number. Two version files complete it:
# VC\Auxiliary\Build\Microsoft.VCToolsVersion.default.txt (same file and format as Visual Studio)
# and version.json (read by ForgeKitCC instead of guessing from folder names).

# The four aliases and where they must point for the given versions.
function Get-MsvcLinks([string]$Root, [string]$Vc, [string]$Sdk) {
  $links = @()
  if ($Vc) { $links += [pscustomobject]@{ Path = (Join-Path $Root "VC\Tools\MSVC\$MsvcAlias"); Target = (Join-Path $Root "VC\Tools\MSVC\$Vc") } }
  if ($Sdk) {
    foreach ($d in 'bin', 'Include', 'Lib') {
      $links += [pscustomobject]@{ Path = (Join-Path $Root "Windows Kits\10\$d\$MsvcAlias"); Target = (Join-Path $Root "Windows Kits\10\$d\$Sdk") }
    }
  }
  return $links
}

function Test-MsvcLink($Link) {
  if (-not (Test-Path -LiteralPath $Link.Path)) { return $false }
  $item = Get-Item -LiteralPath $Link.Path -Force
  if (-not (Test-DirLink $item)) { return $false }
  return ((Get-LinkTarget $Link.Path) -ieq $Link.Target.TrimEnd('\'))
}

# True when every alias exists and points to the active version.
function Test-MsvcLinks([string]$Root, [string]$Vc, [string]$Sdk) {
  $links = @(Get-MsvcLinks $Root $Vc $Sdk)
  if ($links.Count -eq 0) { return $false }
  foreach ($l in $links) { if (-not (Test-MsvcLink $l)) { return $false } }
  return $true
}

# Creates or retargets the aliases. Returns $false when the drive cannot hold junctions
# (FAT32, exFAT, network shares): ForgeKitCC then uses the versioned paths everywhere.
function Set-MsvcLinks([string]$Root, [string]$Vc, [string]$Sdk) {
  $ok = $true
  foreach ($l in (Get-MsvcLinks $Root $Vc $Sdk)) {
    if (Test-MsvcLink $l) { continue }
    if (-not (Test-Path -LiteralPath $l.Target)) { $ok = $false; continue }
    try {
      if (Test-Path -LiteralPath $l.Path) {
        $item = Get-Item -LiteralPath $l.Path -Force
        if (Test-DirLink $item) { Remove-DirLink $l.Path }
        else { throw "$($l.Path) is a real folder, not an alias" }
      }
      New-Item -ItemType Junction -Path $l.Path -Target $l.Target -ErrorAction Stop | Out-Null
      Write-Log 'INFO' "Alias $($l.Path) -> $($l.Target)"
    } catch {
      Write-Log 'WARN' "Cannot create the alias $($l.Path): $($_.Exception.Message)"
      $ok = $false
    }
  }
  return $ok
}

# $InstallDate is given right after an install; otherwise the date already in version.json is kept.
function Write-MsvcVersionFiles([string]$Root, [string]$Vc, [string]$Sdk, [string]$InstallDate = '') {
  $build = Join-Path $Root 'VC\Auxiliary\Build'
  New-Item -ItemType Directory -Force -Path $build | Out-Null
  $txt = Join-Path $build 'Microsoft.VCToolsVersion.default.txt'
  $want = "$Vc`r`n"
  if (-not (Test-Path -LiteralPath $txt) -or [IO.File]::ReadAllText($txt) -ne $want) {
    [IO.File]::WriteAllText($txt, $want, [Text.Encoding]::ASCII)
  }
  $json = Join-Path $Root 'version.json'
  $cur = $null
  if (Test-Path -LiteralPath $json) { try { $cur = Get-Content -Raw -LiteralPath $json | ConvertFrom-Json } catch { } }
  if (-not $InstallDate -and $cur -and (Get-Prop $cur 'msvc') -eq $Vc -and (Get-Prop $cur 'sdk') -eq $Sdk) { return }
  if (-not $InstallDate) { $InstallDate = [string](Get-Prop $cur 'installed' '') }
  if (-not $InstallDate) { $InstallDate = (Get-Date).ToString('s') }
  $text = "{`r`n  `"msvc`": `"$Vc`",`r`n  `"sdk`": `"$Sdk`",`r`n  `"host`": `"x64`",`r`n  `"target`": `"x64`",`r`n  `"installed`": `"$InstallDate`",`r`n  `"forgekitcc`": `"$AppVersion`"`r`n}`r`n"
  [IO.File]::WriteAllText($json, $text, [Text.Encoding]::ASCII)
}

# Completes an existing MSVC install (aliases and version files) without downloading anything.
# Safe to call often: it changes nothing when everything is in place. Never throws.
function Initialize-MsvcLayout {
  try {
    $m = Get-MsvcLayout
    if (-not $m -or -not $m.VcVersion) { return $m }
    if ($m.Links -and (Test-Path -LiteralPath (Join-Path $m.Root 'version.json'))) { return $m }
    Write-MsvcVersionFiles $m.Root $m.VcVersion $m.SdkVersion
    if (-not (Set-MsvcLinks $m.Root $m.VcVersion $m.SdkVersion)) { Write-Log 'WARN' 'MSVC aliases unavailable; using versioned paths.' }
  } catch { Write-Log 'WARN' "Cannot complete the MSVC layout: $($_.Exception.Message)" }
  return (Get-MsvcLayout)
}

# Old MSVC and SDK versions that are no longer active. Each returns the folder's path.
function Get-StaleMsvcDirs {
  $m = Get-MsvcLayout
  if (-not $m -or -not $m.VcVersion) { return @() }
  $stale = @()
  foreach ($parent in $MsvcVersionedParents) {
    $p = Join-Path $m.Root $parent
    if (-not (Test-Path -LiteralPath $p)) { continue }
    $keep = $m.SdkVersion
    if ($parent -eq 'VC\Tools\MSVC') { $keep = $m.VcVersion }
    foreach ($d in (Get-ChildItem -LiteralPath $p -Directory -Force)) {
      if (Test-DirLink $d) { continue }
      if ($d.Name -ieq $keep) { continue }
      if ((Test-VersionName $d.Name) -or $d.Name -like '*.old') { $stale += $d.FullName }
    }
  }
  return $stale
}

# Moves the freshly downloaded tree into msvc\ one piece at a time. Version folders are swapped
# whole, everything else is merged, and the aliases are retargeted only once the new version is in
# place. The old version is deleted last, so a failure halfway leaves the working version active.
function Merge-MsvcTree([string]$Src, [string]$Dest, [string]$Rel = '') {
  foreach ($item in (Get-ChildItem -LiteralPath $Src -Force)) {
    $childRel = $item.Name
    if ($Rel) { $childRel = "$Rel\$($item.Name)" }
    $target = Join-Path $Dest $childRel
    if ($item.PSIsContainer) {
      if ($MsvcVersionedParents -contains $Rel) { Replace-Dir $item.FullName $target }
      else {
        if ((Test-Path -LiteralPath $target) -and (Test-DirLink (Get-Item -LiteralPath $target -Force))) { Remove-DirLink $target }
        if (-not (Test-Path -LiteralPath $target)) { New-Item -ItemType Directory -Path $target | Out-Null }
        Merge-MsvcTree $item.FullName $Dest $childRel
      }
    } else {
      Move-Item -LiteralPath $item.FullName -Destination $target -Force
    }
  }
}

function Install-Msvc($t, [string]$Label) {
  $py = Get-ToolPython
  Update-MsvcScript
  Confirm-MsvcLicense

  # The work folder keeps the downloaded packages, so an interrupted install resumes where it stopped.
  $work = Join-Path $Root '_tmp_msvc'
  New-Item -ItemType Directory -Force -Path $work | Out-Null
  Remove-Dir (Join-Path $work 'msvc')

  $pin = [string](Get-Prop $t 'pin' '')
  $argList = @('-I', $MsvcScript, '--accept-license')
  if ($pin) { $argList += @('--msvc-version', $pin) }
  $ctx = @{ Label = $Label; Work = $work; Tick = 0; Mb = '0' }
  $tick = {
    param($elapsed, $c)
    $c.Tick++
    if ($c.Tick % 4 -eq 1) { $c.Mb = Format-MB (Get-FolderBytes $c.Work) }   # every 2 seconds
    Write-Status ("{0}  downloading and installing  {1} MB  ({2})" -f $c.Label, $c.Mb, (Format-Elapsed $elapsed))
  }
  $code = Invoke-Tracked $py $argList $work $tick $ctx
  if ($code -ne 0) {
    if (-not (Test-Internet)) { throw 'connection lost' }
    throw 'the MSVC download failed'
  }
  $out = Join-Path $work 'msvc'
  if (-not (Test-Path (Join-Path $out 'setup_x64.bat'))) { throw 'the MSVC download did not finish' }
  $newVc = @(Get-VersionDirs (Join-Path $out 'VC\Tools\MSVC') | Select-Object -First 1)
  $newSdk = @(Get-VersionDirs (Join-Path $out 'Windows Kits\10\Include') | Select-Object -First 1)
  if ($newVc.Count -eq 0 -or $newSdk.Count -eq 0) { throw 'unexpected layout in the MSVC download' }

  Write-Status "$Label  installing"
  $dest = Get-ToolDir $t
  if (Test-Path -LiteralPath $dest) { Merge-MsvcTree $out $dest } else { Move-Item -LiteralPath $out -Destination $dest }
  Remove-Dir $work
  Write-MsvcVersionFiles $dest $newVc[0].Name $newSdk[0].Name (Get-Date).ToString('s')
  [void](Set-MsvcLinks $dest $newVc[0].Name $newSdk[0].Name)

  # Only now is the previous version removed. If a console still uses it, it stays until "clean".
  foreach ($old in (Get-StaleMsvcDirs)) {
    Remove-Dir $old
    if (Test-Path -LiteralPath $old) {
      Write-Log 'WARN' "Old version still in use: $old"
      $script:Notes += "The previous MSVC version is still in use and was kept. Close the consoles that use it and run: forgekitcc clean"
    }
  }
  Write-Manifest $t $newVc[0].Name $Label
  Sync-RustConfig -Quiet   # only changes anything on drives without aliases (versioned paths)
}

# ============================================================ update / install / repair
# The build console passes paths through cmd, which uses the console (OEM) code page. Spaces and
# Latin accents are fine; characters outside that code page would reach cmd as "?".
function Test-RootPathEncoding {
  try {
    $oem = [Text.Encoding]::GetEncoding([Globalization.CultureInfo]::CurrentCulture.TextInfo.OEMCodePage)
    if ($oem.GetString($oem.GetBytes($Root)) -ne $Root) {
      Write-Warn "The folder name '$Root' has characters the console code page ($($oem.CodePage)) cannot show. The build console and 'forgekitcc run' will not work from here: move ForgeKitCC to a plain path such as D:\forgekitcc."
      return $false
    }
  } catch { }
  return $true
}

function Invoke-Update([string[]]$Wanted, [switch]$MissingOnly, [switch]$Force) {
  Assert-SystemTools
  [void](Test-RootPathEncoding)
  $selected = @(Select-Tools $Wanted)
  $script:Notes = @()

  Write-Status 'Checking internet connection...'
  if (-not (Test-Internet)) {
    Clear-StatusLine
    Write-Summary 'No internet connection. Nothing was changed.' 'Yellow'
    return $false
  }

  Write-Status 'Checking versions...'
  $plan = @(); $failed = @()
  foreach ($t in $selected) {
    $inst = Get-Installed $t
    if ($MissingOnly -and $inst) { continue }
    if ($t.type -eq 'msvc' -and (-not $inst -or $Force)) {
      # Python may not be installed yet; the MSVC version is resolved when it is installed.
      $plan += [pscustomobject]@{ Tool = $t; Latest = $null }
      continue
    }
    try { $lat = Get-Latest $t }
    catch { $failed += [pscustomobject]@{ Tool = $t.name; Reason = (Get-ShortError $_) }; continue }
    if (-not $lat) { $failed += [pscustomobject]@{ Tool = $t.name; Reason = 'no Windows build found' }; continue }
    if ($Force -or (Test-NeedsUpdate $t $inst $lat)) { $plan += [pscustomobject]@{ Tool = $t; Latest = $lat } }
  }
  Clear-StatusLine

  if ($plan.Count -eq 0 -and $failed.Count -eq 0) {
    if ($MissingOnly) { Write-Summary 'Nothing is missing.' 'Green' } else { Write-Summary 'Everything is up to date.' 'Green' }
    if (-not $MissingOnly) { Save-State @() }
    return $true
  }

  foreach ($f in $failed) { Write-Status (" {0,-7} FAILED: {1}" -f $f.Tool, $f.Reason) 'Red' -Final }

  $done = 0; $i = 0
  foreach ($p in $plan) {
    $i++
    $t = $p.Tool
    if ($p.Latest) { $ver = "$($p.Latest.Version)" } else { $ver = [string](Get-Prop $t 'pin' 'latest') }
    $label = " [{0}/{1}] {2,-7}{3,-10}" -f $i, $plan.Count, $t.name, $ver
    Write-Log 'INFO' "--- $($t.name) $ver"
    try {
      if ($t.type -eq 'msvc') { Install-Msvc $t $label } else { Install-Archive $t $p.Latest $label }
      Write-Status "$label  done" 'Green' -Final
      $done++
    } catch {
      $reason = Get-ShortError $_
      Write-Log 'ERROR' "$($t.name): $($_.Exception.Message)"
      Write-Status "$label  FAILED: $reason" 'Red' -Final
      $failed += [pscustomobject]@{ Tool = $t.name; Reason = $reason }
    }
  }

  $verb = 'updated'
  if ($Force) { $verb = 'reinstalled' } elseif ($MissingOnly) { $verb = 'installed' }
  Write-Summary ''
  $color = 'Green'
  if ($failed.Count -gt 0) { $color = 'Yellow' }
  Write-Summary "$done $verb, $($failed.Count) failed." $color
  foreach ($n in $script:Notes) { Write-Summary $n 'Yellow' }
  if ($failed.Count -gt 0) {
    Write-Summary '      Run the same option again to resume.'
    $hint = Get-LogHint
    if ($hint) { Write-Summary "      $hint" }
  }
  [void](Initialize-MsvcLayout)   # existing installs get their aliases here, without a download
  Clear-StateChecks
  return ($failed.Count -eq 0)
}

# ============================================================ verify
# Returns the names of the tools that have problems.
function Invoke-Verify([string[]]$Wanted, [switch]$Full) {
  $bad = @()
  $noManifest = @()
  [void](Initialize-MsvcLayout)   # existing installs get their aliases here, without a download
  if (-not (Test-RootPathEncoding)) { $bad += 'path' }
  foreach ($t in (Select-Tools $Wanted)) {
    $label = " {0,-7}" -f $t.name
    Write-Status "$label  checking"
    $inst = Get-Installed $t
    if (-not $inst) { Write-Status "$label  not installed" 'Yellow' -Final; $bad += $t.name; continue }
    if (-not $inst.Version) { Write-Status "$label  does not run" 'Red' -Final; $bad += $t.name; continue }
    $r = Test-Manifest $t -Full:$Full -Label $label
    if ($null -eq $r) {
      Write-Status "$label  runs, files not checked (no manifest)" 'Yellow' -Final
      $noManifest += $t.name
      continue
    }
    if ($r.Missing -eq 0 -and $r.Changed -eq 0) {
      Write-Status ("{0}  ok  ({1} {2})" -f $label, $r.Total, $(if ($r.Total -eq 1) { 'file' } else { 'files' })) 'Green' -Final
    } else {
      $parts = @()
      if ($r.Missing) { $parts += "$($r.Missing) missing" }
      if ($r.Changed) { $parts += "$($r.Changed) changed" }
      Write-Status ("{0}  damaged: {1}" -f $label, ($parts -join ', ')) 'Red' -Final
      $bad += $t.name
    }
  }
  if ($noManifest.Count -gt 0) {
    Write-Summary "No manifest for: $($noManifest -join ', '). Run a repair once to create it." 'DarkGray'
  }
  if ($Full) {
    Write-Summary ''
    if (-not (Invoke-TestBuild)) { $bad += 'build' }
    if (-not (Invoke-RustTestBuild)) { $bad += 'rust' }
  }
  return $bad
}

# ============================================================ clean
function Invoke-Clean {
  $targets = @($DownloadDir)
  $targets += @(Get-ChildItem $Root -Directory -Force | Where-Object { -not (Test-DirLink $_) -and ($_.Name -like '_tmp_*' -or $_.Name -like '*.old') } |
    ForEach-Object { $_.FullName })
  $targets += @(Get-StaleMsvcDirs)   # previous MSVC versions kept because they were in use
  $bytes = [long]0; $n = 0; $kept = @()
  foreach ($p in $targets) {
    if (-not (Test-Path -LiteralPath $p)) { continue }
    $size = Get-FolderBytes $p
    Remove-Dir $p
    if (Test-Path -LiteralPath $p) { $kept += $p; continue }
    $bytes += $size; $n++
  }
  Write-Summary "Removed $n temporary folder(s), $(Format-MB $bytes) MB freed." 'Green'
  foreach ($k in $kept) { Write-Warn "Still in use, not removed: $k" }
}
