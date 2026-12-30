# ForgeKitCC - Versions: installed vs available, update checks and cached state.

function Get-Ver([string]$Text) {
  if ($Text -match '(\d+(?:\.\d+){1,3})') { return [version]$Matches[1] }
  return $null
}

function Test-Pin($Version, [string]$Pin) {
  if (-not $Pin) { return $true }
  $s = $Version.ToString()
  return ($s -eq $Pin -or $s.StartsWith("$Pin."))
}

# The full version as text. Only the .NET SDK has previews: [version] can't hold "-rc.1.26425.128",
# so that part travels next to it.
function Get-VerText($Info) {
  $pre = [string](Get-Prop $Info 'Preview' '')
  if ($pre) { return "$($Info.Version)-$pre" }
  return "$($Info.Version)"
}

# What can be typed after "@". Previews must be asked for by their exact name.
function Test-VersionRequest($t, [string]$Text) {
  if ($Text -match '^\d+(\.\d+)*$') { return $true }
  return ($t.type -eq 'dotnet' -and $Text -match '^\d+\.\d+\.\d+-[0-9A-Za-z.-]+$')
}

# Folders inside msvc\ that hold one subfolder per version, and the name of the alias next to them.
$MsvcVersionedParents = @('VC\Tools\MSVC', 'Windows Kits\10\bin', 'Windows Kits\10\Include', 'Windows Kits\10\Lib', 'Windows Kits\10\Source')
$MsvcAlias = 'current'

# Only names like 14.44.35207 or 10.0.26100.0 count as versions ("current" and "x.old" do not).
function Test-VersionName([string]$Name) { return ($Name -match '^\d+(\.\d+)+$') }

# Version folders inside a parent, newest first. The alias is ignored (its name is not a version).
function Get-VersionDirs([string]$Parent) {
  if (-not (Test-Path -LiteralPath $Parent)) { return @() }
  return @(Get-ChildItem -LiteralPath $Parent -Directory -Force | Where-Object { Test-VersionName $_.Name } |
    Sort-Object { [version]$_.Name } -Descending)
}

# The installed MSVC: versions (from version.json, or the newest folders), the real folders and the
# stable paths to hand to other tools (the "current" aliases when they exist, the real folders if not).
function Get-MsvcLayout {
  $t = Get-MsvcTool
  if (-not $t) { return $null }
  $root = Get-ToolDir $t
  $vcRoot = Join-Path $root 'VC\Tools\MSVC'
  $sdkRoot = Join-Path $root 'Windows Kits\10'
  if (-not (Test-Path -LiteralPath $vcRoot)) { return $null }
  $vc = ''; $sdk = ''
  $json = Join-Path $root 'version.json'
  if (Test-Path -LiteralPath $json) {
    try { $v = Get-Content -Raw -LiteralPath $json | ConvertFrom-Json; $vc = [string](Get-Prop $v 'msvc' ''); $sdk = [string](Get-Prop $v 'sdk' '') } catch { }
  }
  if (-not $vc -or -not (Test-Path -LiteralPath (Join-Path $vcRoot $vc))) {
    $vc = ''
    $d = @(Get-VersionDirs $vcRoot | Select-Object -First 1)
    if ($d.Count -gt 0) { $vc = $d[0].Name }
  }
  if (-not $sdk -or -not (Test-Path -LiteralPath (Join-Path $sdkRoot "Include\$sdk"))) {
    $sdk = ''
    $d = @(Get-VersionDirs (Join-Path $sdkRoot 'Include') | Select-Object -First 1)
    if ($d.Count -gt 0) { $sdk = $d[0].Name }
  }
  $links = Test-MsvcLinks $root $vc $sdk
  $vcName = $vc; $sdkName = $sdk
  if ($links) { $vcName = $MsvcAlias; $sdkName = $MsvcAlias }
  return [pscustomobject]@{
    Root       = $root
    VcVersion  = $vc
    SdkVersion = $sdk
    Setup      = (Join-Path $root 'setup_x64.bat')
    Links      = $links                                   # $false = versioned paths are in use (plan B)
    VcDir      = (Join-Path $vcRoot $vc)                  # real folder of the active version
    VcToolsDir = (Join-Path $vcRoot $vcName)              # stable path (alias when available)
    SdkDir     = $sdkRoot
    SdkBin     = (Join-Path $sdkRoot "bin\$sdkName")
    SdkInclude = (Join-Path $sdkRoot "Include\$sdkName")
    SdkLib     = (Join-Path $sdkRoot "Lib\$sdkName")
  }
}

# Paths and variables that describe the active MSVC with stable names (what setup_x64.bat sets,
# built from the aliases). Used by the build console, by "rust enable" and by verify.
function Get-MsvcEnv($m) {
  if (-not $m -or -not $m.VcVersion) { return $null }
  $bins = @((Join-Path $m.VcToolsDir 'bin\Hostx64\x64'))
  $includes = @((Join-Path $m.VcToolsDir 'include'))
  $libs = @((Join-Path $m.VcToolsDir 'lib\x64'))
  if ($m.SdkVersion) {
    $bins += @((Join-Path $m.SdkBin 'x64'), (Join-Path $m.SdkBin 'x64\ucrt'))
    foreach ($d in 'ucrt', 'shared', 'um', 'winrt', 'cppwinrt') { $includes += (Join-Path $m.SdkInclude $d) }
    $libs += @((Join-Path $m.SdkLib 'ucrt\x64'), (Join-Path $m.SdkLib 'um\x64'))
  }
  return [pscustomobject]@{
    Bin      = $bins
    Include  = $includes
    Lib      = $libs
    Cl       = (Join-Path $bins[0] 'cl.exe')
    Link     = (Join-Path $bins[0] 'link.exe')
    LibExe   = (Join-Path $bins[0] 'lib.exe')
  }
}

function Get-Installed($t) {
  if ($t.type -eq 'msvc') {
    $m = Get-MsvcLayout
    if (-not $m -or -not $m.VcVersion -or -not (Test-Path $m.Setup)) { return $null }
    $sdkBuild = 0
    $sv = Get-Ver $m.SdkVersion
    if ($sv) { $sdkBuild = $sv.Build }
    return [pscustomobject]@{ Version = (Get-Ver $m.VcVersion); Sdk = $sdkBuild }
  }
  $exe = Join-Path (Get-ToolDir $t) (Get-Prop $t 'exe' '')
  if (-not (Test-Path $exe -PathType Leaf)) { return $null }
  if ($t.type -eq 'vscode') {
    # Code.exe is a GUI program: read the version from the file instead of running it.
    try { return [pscustomobject]@{ Version = (Get-Ver ([string](Get-Item $exe).VersionInfo.ProductVersion)) } }
    catch { return [pscustomobject]@{ Version = $null } }
  }
  try { $out = Invoke-Capture $exe @(Get-Prop $t 'versionArgs' @('--version')) }
  catch { return [pscustomobject]@{ Version = $null } }
  if ($t.type -eq 'dotnet') {
    # --list-sdks prints "10.0.405 [folder]", the newest one last. --version is not used: it obeys
    # the global.json of the current folder and fails when that asks for another SDK.
    $sdk = Split-DotnetVersion ((([string]($out | Select-Object -Last 1)) -split ' ')[0])
    if ($sdk) { return $sdk }
    return [pscustomobject]@{ Version = $null }
  }
  return [pscustomobject]@{ Version = (Get-Ver ($out -join ' ')) }
}

# ============================================================ .NET SDK
$DotnetIndexUrl = 'https://builds.dotnet.microsoft.com/dotnet/release-metadata/releases-index.json'

# "11.0.100-rc.1.26425.128" -> Version 11.0.100, Preview "rc.1.26425.128". $null if it is not a version.
function Split-DotnetVersion([string]$Text) {
  if ($Text -notmatch '^(\d+\.\d+\.\d+)(?:-(.+))?$') { return $null }
  return [pscustomobject]@{ Version = [version]$Matches[1]; Preview = [string]$Matches[2] }
}

# Every SDK of one channel that has a win-x64 zip. Microsoft publishes a SHA-512 for each file; the
# few very old ones without it are left out, so nothing can be installed unchecked.
function Get-DotnetSdks($Channel) {
  $data = Get-Json $Channel.'releases.json'
  $seen = @{}
  foreach ($r in @($data.releases)) {
    # "sdks" has every SDK of the release; "sdk" the main one, which old releases don't repeat in "sdks".
    foreach ($s in (@(Get-Prop $r 'sdks' @()) + @(Get-Prop $r 'sdk' @()))) {
      $name = [string](Get-Prop $s 'version' '')
      $v = Split-DotnetVersion $name
      if (-not $v -or $seen[$name]) { continue }
      $f = @(Get-Prop $s 'files' @()) | Where-Object { (Get-Prop $_ 'rid') -eq 'win-x64' -and $_.name -like '*.zip' } | Select-Object -First 1
      if (-not $f -or [string](Get-Prop $f 'hash' '') -notmatch '^[0-9a-f]{128}$' -or $f.url -notlike 'https://*') { continue }
      $seen[$name] = $true
      [pscustomobject]@{
        Version = $v.Version; Preview = $v.Preview; Url = $f.url; File = "dotnet-sdk-$name-win-x64.zip"; Size = [long]0
        Sha256 = ''; Sha512 = $f.hash; Eol = ((Get-Prop $Channel 'support-phase' '') -eq 'eol')
      }
    }
  }
}

# ============================================================ available versions
# The lists are kept for a few minutes, so choosing a version and installing it asks only once.
$script:VersionCache = @{}
$VersionCacheMinutes = 10
$GithubPageSize = 40
$GithubMaxPages = 10

# Every version offered for this PC, newest first. GitHub lists its releases in pages: $Pages is how
# many to read (1 is enough for the newest one). For the .NET SDK a page is a channel (11.0, 10.0...).
# The other sources always give the complete list.
function Get-Available($t, [int]$Pages = 1) {
  $c = $script:VersionCache[$t.name]
  if (-not $c -or ((Get-Date) - $c.Time).TotalMinutes -ge $VersionCacheMinutes) {
    $c = @{ Time = (Get-Date); Pages = 0; Complete = $false; List = @() }
  }
  switch ($t.type) {
    'github' {
      while (-not $c.Complete -and $c.Pages -lt [Math]::Min($Pages, $GithubMaxPages)) {
        $page = $c.Pages + 1
        $releases = Get-Json "https://api.github.com/repos/$($t.repo)/releases?per_page=$GithubPageSize&page=$page"
        $releases = @($releases)   # two steps: PowerShell 5.1 returns a JSON list as one object
        foreach ($r in $releases) {
          if ($r.prerelease -or $r.draft) { continue }
          $v = Get-Ver $r.tag_name
          if (-not $v) { continue }
          $a = @($r.assets) | Where-Object { $_.name -match $t.asset } | Select-Object -First 1
          if (-not $a) { continue }
          $sha = ''
          $digest = [string](Get-Prop $a 'digest' '')
          if ($digest -like 'sha256:*') { $sha = $digest.Substring(7) }
          $c.List += [pscustomobject]@{
            Version = $v; Url = $a.browser_download_url; File = $a.name; Size = [long](Get-Prop $a 'size' 0); Sha256 = $sha
          }
        }
        $c.Pages = $page
        if ($releases.Count -lt $GithubPageSize) { $c.Complete = $true }
      }
    }
    'nuget' {
      if (-not $c.Complete) {
        $pkg = ([string]$t.package).ToLower()
        $index = Get-Json "https://api.nuget.org/v3-flatcontainer/$pkg/index.json"
        foreach ($s in @($index.versions)) {
          if ($s -notmatch '^\d+(\.\d+)+$') { continue }       # skip pre-releases
          $c.List += [pscustomobject]@{
            Version = (Get-Ver $s); Url = "https://api.nuget.org/v3-flatcontainer/$pkg/$s/$pkg.$s.nupkg"
            File = "$pkg.$s.zip"; Size = [long]0; Sha256 = ''
          }
        }
        $c.Complete = $true
      }
    }
    'vscode' {
      if (-not $c.Complete) {
        # Only version numbers; Get-Latest asks for the address of the chosen one.
        $all = Get-Json 'https://update.code.visualstudio.com/api/releases/stable/win32-x64-archive'
        foreach ($s in @($all)) {
          if ($s -notmatch '^\d+(\.\d+)+$') { continue }
          $c.List += [pscustomobject]@{ Version = (Get-Ver $s); Url = ''; File = "vscode-$s.zip"; Size = [long]0; Sha256 = '' }
        }
        $c.Complete = $true
      }
    }
    'dotnet' {
      if (-not $c.Channels) {
        $index = Get-Json $DotnetIndexUrl
        $c.Channels = @($index.'releases-index' | Sort-Object { [version]$_.'channel-version' } -Descending)
      }
      while (-not $c.Complete -and $c.Pages -lt $Pages) {
        if ($c.Pages -lt $c.Channels.Count) { $c.List += @(Get-DotnetSdks $c.Channels[$c.Pages]) }
        $c.Pages++
        if ($c.Pages -ge $c.Channels.Count) { $c.Complete = $true }
      }
    }
    'msvc' {
      if (-not $c.Complete) {
        Update-MsvcScript
        $text = (Invoke-Capture (Get-ToolPython) @('-I', $MsvcScript, '--show-versions')) -join "`n"
        $msvcList = @(); $sdkList = @()
        if ($text -match 'MSVC versions:\s*([^\n]+)')        { $msvcList = @($Matches[1].Trim() -split '\s+') }
        if ($text -match 'Windows SDK versions:\s*([^\n]+)') { $sdkList  = @($Matches[1].Trim() -split '\s+') }
        $sdk = $sdkList | ForEach-Object { if ($_ -match '(\d{5})') { [int]$Matches[1] } } |
          Sort-Object -Descending | Select-Object -First 1
        foreach ($s in $msvcList) {
          $v = Get-Ver $s
          if ($v) { $c.List += [pscustomobject]@{ Version = $v; Sdk = $sdk } }
        }
        $c.Complete = $true
      }
    }
  }
  $c.List = @($c.List | Sort-Object -Property Version -Descending)
  $script:VersionCache[$t.name] = $c
  return $c.List
}

function Test-AllVersionsRead($t) {
  $c = $script:VersionCache[$t.name]
  return ($c.Complete -or ($t.type -eq 'github' -and $c.Pages -ge $GithubMaxPages))
}

# The version to install: the newest one that the pin allows. "Newest" holds the newest of all, so
# callers can tell when the pin is keeping the tool on an older one. Previews are offered only when
# the pin is their exact name.
function Get-Latest($t) {
  $pin = [string](Get-Prop $t 'pin' '')
  $allowed = { (Test-Pin (Get-VerText $_) $pin) -and (-not (Get-Prop $_ 'Preview' '') -or (Get-VerText $_) -eq $pin) }
  $pages = 1
  $list = @(Get-Available $t $pages)
  $hit = $list | Where-Object $allowed | Select-Object -First 1
  while (-not $hit -and ($pin -or $t.type -eq 'dotnet') -and -not (Test-AllVersionsRead $t)) {   # an old version: read further back
    $pages++
    $list = @(Get-Available $t $pages)
    $hit = $list | Where-Object $allowed | Select-Object -First 1
  }
  if (-not $hit) {
    if ($t.type -eq 'msvc' -and $pin) { throw "MSVC $pin is no longer offered (available: $(($list | ForEach-Object { $_.Version }) -join ', '))" }
    return $null
  }
  if ($t.type -eq 'msvc') { return [pscustomobject]@{ Version = $hit.Version; Sdk = $hit.Sdk; Newest = $list[0].Version } }
  $newest = $list | Where-Object { -not (Get-Prop $_ 'Preview' '') } | Select-Object -First 1
  $res = [pscustomobject]@{
    Version = $hit.Version; Preview = (Get-Prop $hit 'Preview' ''); Url = $hit.Url; File = $hit.File; Size = $hit.Size
    Sha256 = $hit.Sha256; Sha512 = (Get-Prop $hit 'Sha512' ''); Newest = (Get-Prop $newest 'Version' $hit.Version)
  }
  if ($t.type -eq 'vscode') {
    $u = Get-Json "https://update.code.visualstudio.com/api/versions/$($hit.Version)/win32-x64-archive/stable"
    if (-not (Get-Prop $u 'url')) { return $null }
    $res.Url = [string]$u.url
    $res.Sha256 = [string](Get-Prop $u 'sha256hash' '')
  }
  return $res
}

# True when a version must be installed: something newer, or a pin that the installed one doesn't
# match (which is how an older version is chosen).
function Test-NeedsUpdate($t, $Installed, $Latest) {
  if (-not $Latest) { return $false }
  if (-not $Installed -or -not $Installed.Version) { return $true }
  if (-not (Test-Pin (Get-VerText $Installed) ([string](Get-Prop $t 'pin' '')))) { return $true }
  if ((Get-Prop $Installed 'Preview' '') -and (Get-VerText $Installed) -ne (Get-VerText $Latest)) { return $true }   # leaving a preview
  if ($Latest.Version -gt $Installed.Version) { return $true }
  if ($t.type -eq 'msvc') { return ($Installed.Sdk -lt $Latest.Sdk) }
  return $false
}

# "newest is 3.15.3, kept on 3.12", or '' when the newest version is the one offered.
function Get-PinNote($t, $Latest) {
  $pin = [string](Get-Prop $t 'pin' '')
  if (-not $pin -or -not $Latest -or $Latest.Newest -le $Latest.Version) { return '' }
  return "newest is $($Latest.Newest), kept on $pin"
}

# The versions worth showing: the newest of each series (4.3.6 stands for 4.3.x), newest first.
# With -All, every version.
function Get-VersionChoices($t, [int]$Max = 12, [switch]$All) {
  $pages = 1
  while ($true) {
    $pick = @()
    $seen = @{}
    foreach ($x in @(Get-Available $t $pages)) {
      if (Get-Prop $x 'Preview' '') { continue }
      $series = "$($x.Version.Major).$($x.Version.Minor)"
      if ($All -or -not $seen[$series]) { $pick += $x }
      $seen[$series] = $true
    }
    if ((Test-AllVersionsRead $t) -or (-not $All -and $pick.Count -ge $Max)) { break }
    $pages++
  }
  if (-not $All) { $pick = @($pick | Select-Object -First $Max) }
  return $pick
}

function Get-VersionMark($t, $Offered, $Installed, $Newest) {
  $Version = $Offered.Version
  $marks = @()
  if ($Version -eq $Newest) { $marks += 'newest' }
  if ($Installed -and $Installed.Version -and (Test-Pin (Get-VerText $Installed) "$Version")) { $marks += 'installed' }
  if ($t.type -eq 'msvc' -and "$Version" -eq '14.44') { $marks += 'last of Visual Studio 2022' }
  if (Get-Prop $Offered 'Eol' $false) { $marks += 'out of support' }
  return ($marks -join ', ')
}

# forgekitcc versions [tools] [--all]
function Show-Versions([string[]]$Wanted, [switch]$All) {
  $tools = $script:Tools
  if ($Wanted -and $Wanted -notcontains 'all') { $tools = Select-Tools $Wanted }
  $ok = $true
  foreach ($t in $tools) {
    Write-Status "Searching versions...  $($t.name)"
    try { $list = @(Get-VersionChoices $t -All:$All) }
    catch { Clear-StatusLine; Write-Summary "$($t.name): $(Get-ShortError $_)" 'Red'; $ok = $false; continue }
    $inst = Get-Installed $t
    Clear-StatusLine
    $pin = [string](Get-Prop $t 'pin' '')
    $keep = 'follows the newest'
    if ($pin) { $keep = "kept on $pin" }
    Write-Summary "$($t.name)  (installed: $(Format-Ver $t $inst); $keep)" 'Cyan'
    foreach ($x in $list) { Write-Summary ("  {0,-12} {1}" -f $x.Version, (Get-VersionMark $t $x $inst $list[0].Version)).TrimEnd() }
  }
  Write-Summary ''
  if (-not $All) { Write-Summary 'This is the newest of each series; --all shows every version.' 'DarkGray' }
  Write-Summary 'Install one: forgekitcc install <tool>@<version>   Back to the newest: forgekitcc update <tool>@latest' 'DarkGray'
  return $ok
}
function Format-Ver($t, $Info) {
  if (-not $Info) { return '-' }
  if ($t.type -eq 'msvc') {
    if ($Info.Sdk) { return "$($Info.Version) / SDK $($Info.Sdk)" }
    return "$($Info.Version)"
  }
  if ($Info.Version) { return (Get-VerText $Info) }
  return '?'
}

# ============================================================ cached state
# state.json holds the last update check (checked, pending) and the kit's folder (root), which is
# how ForgeKitCC notices that it was moved.
function Read-State {
  try { if (Test-Path $StateFile) { return (Get-Content -Raw $StateFile | ConvertFrom-Json) } } catch { }
  return $null
}

# Merges values into state.json. A $null value removes the key.
function Write-State([hashtable]$Values) {
  try {
    $h = [ordered]@{}
    $s = Read-State
    if ($s) { foreach ($p in $s.PSObject.Properties) { $h[$p.Name] = $p.Value } }
    foreach ($k in $Values.Keys) { if ($null -eq $Values[$k]) { $h.Remove($k) } else { $h[$k] = $Values[$k] } }
    [IO.File]::WriteAllText($StateFile, (($h | ConvertTo-Json) + "`r`n"), (New-Object Text.UTF8Encoding $false))
  } catch { }
}

function Save-State([string[]]$Pending) { Write-State @{ checked = (Get-Date).ToString('o'); pending = @($Pending) } }
function Clear-StateChecks { Write-State @{ checked = $null; pending = $null } }

function Get-CachedPending {
  try {
    $s = Read-State
    if ($s) { return @($s.pending | Where-Object { $_ }) }
  } catch { }
  return @()
}

function Get-StatusRows([switch]$Quick) {
  $rows = @(); $pending = @(); $reached = 0
  foreach ($t in $script:Tools) {
    if ($Quick -and $t.type -eq 'msvc') { continue }   # the MSVC manifest is slow to fetch
    $inst = Get-Installed $t
    if ((Test-Optional $t) -and -not $inst) {
      $rows += [pscustomobject]@{ Tool = $t.name; Installed = '-'; Available = '-'; Status = 'optional'; Size = '-'; Bytes = $null; Error = $null; Note = '' }
      continue
    }
    $lat = $null; $err = $null
    try { $lat = Get-Latest $t; $reached++ } catch { $err = Get-ShortError $_ }
    if ($err)                               { $state = 'no data' }
    elseif (-not $lat)                      { $state = 'no Windows build' }
    elseif (-not $inst)                     { $state = 'MISSING'; $pending += $t.name }
    elseif (Test-NeedsUpdate $t $inst $lat) { $state = 'UPDATE';  $pending += $t.name }
    else                                    { $state = 'up to date' }
    $bytes = $null
    if (-not $Quick -and $inst) { $bytes = Get-ToolSize $t }
    $rows += [pscustomobject]@{
      Tool = $t.name; Installed = (Format-Ver $t $inst); Available = (Format-Ver $t $lat); Status = $state
      Size = (Format-Size $bytes); Bytes = $bytes; Error = $err; Note = (Get-PinNote $t $lat)
    }
  }
  if ($reached -gt 0) { Save-State $pending }
  return $rows
}

function Show-Status {
  if (-not (Test-Internet)) { Write-Warn 'No internet connection. Showing installed versions only.' }
  Write-Status 'Checking versions...'
  $rows = Get-StatusRows
  Clear-StatusLine
  $rows | Format-Table Tool, Installed, Available, Status, @{ Label = 'Size'; Expression = { $_.Size }; Align = 'Right' } -AutoSize |
    Out-String -Width 200 | ForEach-Object { Write-Summary $_.TrimEnd() }
  $total = ($rows | Where-Object { $null -ne $_.Bytes } | Measure-Object -Property Bytes -Sum).Sum
  if ($total) { Write-Summary "Total installed: $(Format-Size ([long]$total))" }
  $rows | Where-Object { $_.Note } | ForEach-Object { Write-Summary "$($_.Tool): $($_.Note). See: forgekitcc versions $($_.Tool)" 'DarkGray' }
  $rows | Where-Object { $_.Error } | ForEach-Object { Write-Detail "  $($_.Tool): $($_.Error)" }
  $m = Get-MsvcLayout
  if ($m -and $m.VcVersion) {
    $mode = 'current aliases'; if (-not $m.Links) { $mode = 'versioned paths (no junction support on this drive)' }
    $rust = 'disabled'; if (Test-RustEnabled) { $rust = 'enabled' }
    Write-Summary "MSVC paths: $mode. Rust outside the console: $rust."
  }
  if ($rows | Where-Object { $_.Status -in @('UPDATE', 'MISSING') }) { Write-Summary "`nRun: forgekitcc update" 'Yellow' }
  Show-PathAndVsWarnings
}

# Weekly check shown when the build console opens. Silent when offline.
function Invoke-Notify {
  try {
    $pending = $null
    $s = Read-State
    if ($s -and (Get-Prop $s 'checked')) {
      if (((Get-Date) - [datetime]$s.checked).TotalDays -lt $CheckIntervalDays) { $pending = @($s.pending | Where-Object { $_ }) }
    }
    if ($null -eq $pending) {
      if (-not (Test-Internet 3)) { return }
      $script:HttpTimeout = 5
      $pending = @(Get-StatusRows -Quick | Where-Object { $_.Status -in @('UPDATE', 'MISSING') } | ForEach-Object { $_.Tool })
    }
    if ($pending.Count -gt 0) { Write-Host "Updates available: $($pending -join ', ')  (run: forgekitcc update)" -ForegroundColor Yellow }
  } catch { }
}
