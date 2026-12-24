# ForgeKitCC - Python commands: py.exe, pip.exe and pip3.exe in python\Scripts.
#
# The portable Python has none of them, but many instructions and scripts use "py" and "pip". They
# are made from the launcher that comes with pip, so nothing is downloaded. They find python.exe
# relative to their own folder and keep working when ForgeKitCC is moved. They are .exe files and
# not .bat because a .bat called without "call" ends the script that called it.

$PipCommandCode = @"
import sys
from pip._internal.cli.main import main
sys.exit(main())
"@

# "py" stands in for the launcher of the python.org installer. If that one is installed, everything
# is handed over to it, so "py -3.13" keeps finding the Pythons it knows about.
$PyCommandCode = @"
import os, re, signal, subprocess, sys

def run(command):
    signal.signal(signal.SIGINT, signal.SIG_IGN)   # Ctrl+C is for the program, not for this launcher
    return subprocess.call(command)

def main(args):
    python = os.path.abspath(sys.executable)
    for folder in (os.environ.get('SystemRoot', ''), os.path.join(os.environ.get('LOCALAPPDATA', ''), 'Programs', 'Python', 'Launcher')):
        official = os.path.join(folder, 'py.exe')
        if folder and os.path.isfile(official):
            return run([official] + args)
    here = '%d.%d' % sys.version_info[:2]
    first = args[0] if args else ''
    if first in ('-0', '-0p', '--list', '--list-paths'):
        print(' -V:%s *        %s' % (here, python if 'p' in first else 'Python %s (ForgeKitCC)' % here))
        return 0
    asked = re.match(r'-(?:V:)?(\d+(?:\.\d+)?)(?:-64)?`$', first)
    if asked:
        if asked.group(1) not in (here, here.split('.')[0]):
            print('Python %s is not installed. ForgeKitCC has Python %s.' % (asked.group(1), here), file=sys.stderr)
            return 103
        return run([python] + args[1:])
    venv = os.path.join(os.environ.get('VIRTUAL_ENV', ''), 'Scripts', 'python.exe')
    if os.environ.get('VIRTUAL_ENV') and os.path.isfile(venv):
        python = venv
    return run([python] + args)

sys.exit(main(sys.argv[1:]))
"@

# Launcher program + "#!" line + zip with __main__.py: the format of every pip command on Windows.
function New-PythonCommand([byte[]]$Launcher, [string]$Code, [string]$PythonOptions, [string]$OutFile) {
  Add-Type -AssemblyName System.IO.Compression
  $utf8 = New-Object Text.UTF8Encoding $false
  $zipStream = New-Object IO.MemoryStream
  $zip = New-Object IO.Compression.ZipArchive($zipStream, [IO.Compression.ZipArchiveMode]::Create, $true)
  $entry = $zip.CreateEntry('__main__.py').Open()
  $bytes = $utf8.GetBytes($Code.Replace("`r`n", "`n"))
  $entry.Write($bytes, 0, $bytes.Length)
  $entry.Dispose(); $zip.Dispose()
  $line = $utf8.GetBytes(('#!"<launcher_dir>\..\python.exe" ' + $PythonOptions).TrimEnd() + "`n")
  [IO.File]::WriteAllBytes($OutFile, [byte[]]($Launcher + $line + $zipStream.ToArray()))
}

# Creates the commands that are missing. Commands that pip wrote itself hold an absolute path, so
# -Force replaces them after the kit was moved. Never throws.
function Initialize-PythonCommands([switch]$Force) {
  try {
    $t = Get-PythonTool
    if (-not $t) { return }
    $dir = Get-ToolDir $t
    $base = Join-Path $dir 'Lib\site-packages\pip\_vendor\distlib\t64.exe'
    if (-not (Test-Path -LiteralPath (Join-Path $dir 'python.exe')) -or -not (Test-Path -LiteralPath $base)) { return }
    $scripts = Join-Path $dir 'Scripts'
    $launcher = $null
    foreach ($c in @(@('py.exe', $PyCommandCode, '-I'), @('pip.exe', $PipCommandCode, ''), @('pip3.exe', $PipCommandCode, ''))) {
      $out = Join-Path $scripts $c[0]
      if (-not $Force -and (Test-Path -LiteralPath $out)) { continue }
      if (-not $launcher) { $launcher = [IO.File]::ReadAllBytes($base); New-Item -ItemType Directory -Force -Path $scripts | Out-Null }
      New-PythonCommand $launcher $c[1] $c[2] $out
      Write-Log 'INFO' "Created python\Scripts\$($c[0])"
    }
  } catch { Write-Log 'WARN' "Cannot create the Python commands: $($_.Exception.Message)" }
}
