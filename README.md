# ForgeKitCC

**A portable C/C++ toolchain for Windows.** It puts the **Visual Studio 2022 compiler (MSVC v143)**, the **Windows SDK**, **clang-cl (LLVM)**, **CMake**, **Ninja** and **Python** in one folder, plus two optional tools: a portable **VS Code** and the **.NET SDK**, to build C# projects. You don't install Visual Studio, and you don't need admin rights. **Rust** (`cargo`) can use this MSVC too, from any terminal, so Visual Studio Build Tools is not needed for it either.

Version **0.6.0**. For step-by-step help with common tasks, see **[GUIDE.md](GUIDE.md)**.

---

## Contents

1. [Requirements](#1-requirements)
2. [Quick start](#2-quick-start)
3. [The menu](#3-the-menu)
4. [Commands](#4-commands)
5. [The build console, `run` and Rust](#5-the-build-console-run-and-rust)
6. [Updates, interrupted downloads and logs](#6-updates-interrupted-downloads-and-logs)
7. [Checking and repairing the installation](#7-checking-and-repairing-the-installation)
8. [Configuration (tools.json)](#8-configuration-toolsjson)
9. [Folder layout](#9-folder-layout)
10. [Limitations](#10-limitations)
11. [Uninstalling](#11-uninstalling)
12. [Changes](#12-changes)

---

## 1. Requirements

- Windows 10 version 1803 or newer, or Windows 11, 64-bit. These versions include `curl.exe` and `tar.exe`.
- About 4 GB of free space, plus 0.8 GB if you add the .NET SDK.
- An internet connection to install and update. Everything else works offline.
- No admin rights.

---

## 2. Quick start

1. Extract the `forgekitcc` folder to a short path, for example `D:\forgekitcc`. Spaces and accents are fine; characters your console can't show (for example Chinese on a Western Windows) are not, and the check tells you so.
2. Double-click `forgekitcc.bat` to open the menu.
3. Press **3** (Install / update), then **1** (Update all). It shows the versions it found; press **y** to download them. When asked, accept the Visual Studio Build Tools license.
4. Press **4** (Check installation), then **2** (Full check + test build) to confirm everything works.
5. Press **1** to open the build console and start working.

The first install downloads about 2–3 GB.

---

## 3. The menu

Run `forgekitcc` with no command, or double-click `forgekitcc.bat`. The menu opens straight away. It doesn't touch the network and waits for you to press a key.

```
 ForgeKitCC v0.6.0
 ----------------------------------------------------------
 python ok   ninja ok   cmake ok   llvm UPDATE   msvc ok   vscode off   dotnet off

  1  Open build console
  2  Open VS Code
  3  Install / update
  4  Check installation
  5  Settings
  0  Exit

 Press a number:
```

The top line shows the state of each tool: `ok`, `UPDATE` (a newer version was found in the last check), `missing`, `broken` (it is installed but won't run) or `off` (an optional tool that isn't installed).

| Menu | Options |
|---|---|
| **1 Open build console** | Opens a new console window with every tool loaded. |
| **2 Open VS Code** | Asks for a project folder and opens it in VS Code with every tool loaded. The first time, it offers to install VS Code. |
| **3 Install / update** | `1` Update all · `2` Choose tools (shows the version and disk size of each tool) · `3` Choose a version, newest or older. All of them search the newest versions, show what they found and ask before downloading. |
| **4 Check installation** | `1` Quick check · `2` Full check + test build. If problems are found, it offers to repair them. |
| **5 Settings** | `1` Add to PATH · `2` Remove from PATH · `3` Open log folder · `4` Clean temp files · `5` Rust outside the console (enable or disable) |

You only press the number; there's no need to press Enter. `0` or `Esc` goes back.

---

## 4. Commands

Every menu option also exists as a command, which is useful for scripts.

| Command | What it does |
|---|---|
| `forgekitcc` | Opens the menu. |
| `forgekitcc status` | Shows the installed and available version and the disk size of each tool, plus the total. |
| `forgekitcc versions [tools]` | Lists the versions you can install: the newest of each series. `--all` lists every one. |
| `forgekitcc update [tools]` | Searches the newest versions, installs missing tools and updates the rest. |
| `forgekitcc install [tools]` | Installs missing tools only. |
| `forgekitcc install cmake@4.1` | Installs that version, older or newer than the one you have, and stays on it. |
| `forgekitcc update cmake@latest` | Goes back to following the newest version. |
| `forgekitcc repair [tools]` | Reinstalls tools, which fixes damaged installs. |
| `forgekitcc verify [tools]` | Checks that every installed file is present and the right size. |
| `forgekitcc verify --full` | Also checks the file contents and builds a test program. |
| `forgekitcc env` | Loads the build environment into the current console. |
| `forgekitcc run <command> [args]` | Runs one command with the build environment and returns its exit code, for example `forgekitcc run cargo build --release` or `forgekitcc run dotnet build`. Works from cmd, PowerShell and Git Bash; opens no window and shows no update notice. |
| `forgekitcc rust enable` | Lets `cargo` use this MSVC from any terminal. Writes one block into your Cargo configuration, with a backup. |
| `forgekitcc rust disable` | Removes that block. Nothing else in the file changes. |
| `forgekitcc rust status` | Shows whether it is active, whether its paths exist, and which Visual Studio other tools see. |
| `forgekitcc code [folder]` | Opens VS Code on a folder (default: the current one) with the build environment. |
| `forgekitcc code --init` | Also adds build (Ctrl+Shift+B) and debug (F5) settings to the folder. |
| `forgekitcc path add` / `remove` | Adds the tools to your user PATH, or removes them. |
| `forgekitcc path fix` | Replaces ForgeKitCC entries in your user PATH that contain a version number, point to the old folder or no longer exist. Other entries are never touched. |
| `forgekitcc clean` | Deletes downloads, temporary folders and MSVC versions that an update replaced. |
| `forgekitcc version` | Shows the version. |
| `forgekitcc help` | Shows the help. |

**Tools:** `python`, `ninja`, `cmake`, `llvm`, `msvc`, `vscode`, `dotnet`, or `all`, which is the default. `vscode` and `dotnet` are optional: `all` skips each one until you install it, for example with `forgekitcc install dotnet`. For example: `forgekitcc update llvm cmake`.

**Options:**

| Option | Effect |
|---|---|
| `--verbose`, `-v` | Shows more detail on screen. |
| `--quiet`, `-q` | Shows only errors and the final summary. |
| `--accept-license` | Accepts the Visual Studio Build Tools license without asking. |
| `--all` | With `versions`: lists every version instead of the newest of each series. |
| `--init` | With `code`: adds `.vscode\tasks.json` and `launch.json` if they don't exist. |

---

## 5. The build console, `run` and Rust

There are three ways to use the tools. Pick the one that fits:

| Way | Use it when | How |
|---|---|---|
| **Build console** | You work by hand in a terminal: `cl`, `cmake`, `cargo`, `pip`… | Menu **1**, double-click `env.bat`, or `forgekitcc env` in an open console. |
| **`forgekitcc run`** | A script, an IDE task or another program runs one command and needs the compilers. | `forgekitcc run cmake --build build`, `forgekitcc run cargo test`. Nothing else in that terminal changes. |
| **`rust enable`** | You want plain `cargo build` to work in *any* terminal, VS Code or rust-analyzer, without opening the console first. | `forgekitcc rust enable`, once. Undo with `rust disable`. |

### The build console

Inside it you can use `cl`, `link`, `rc`, `clang-cl`, `cmake`, `ninja`, `python` and `pip`, and `code` and `dotnet` when they are installed. MSVC's `INCLUDE` and `LIB` variables are set, and so are the variables that help other tools find the portable MSVC:

| Variable | Helps |
|---|---|
| `VCINSTALLDIR`, `VCToolsInstallDir`, `VSCMD_ARG_TGT_ARCH`… | Rust (`cargo`), the `cc` crate and other tools that look for MSVC |
| `WindowsSdkDir`, `WindowsSDKVersion`, `WindowsSdkVerBinPath`, `UCRTVersion` | Tools that look for the Windows SDK |
| `DISTUTILS_USE_SDK=1`, `MSSdk=1` | `pip` when it compiles packages that contain C code |
| `CMAKE_GENERATOR=Ninja` | CMake uses Ninja when a project doesn't choose a generator |
| `DOTNET_ROOT`, `DOTNET_MULTILEVEL_LOOKUP=0` | .NET programs use the kit's .NET (only when `dotnet` is installed, like the next row) |
| `DOTNET_CLI_TELEMETRY_OPTOUT=1`, `DOTNET_NOLOGO=1`, `DOTNET_ADD_GLOBAL_TOOLS_TO_PATH=false` | No telemetry, no welcome text, and the SDK doesn't add its tools folder to your user PATH |

Every path in them goes through the `current` aliases (see section 9), so they stay valid after an MSVC update. Once a week, opening the console also checks for updates. Without internet it skips the check silently.

### `forgekitcc run`

`forgekitcc run <command> [arguments]` loads the same environment, runs the command and returns its exit code. The console you called it from is left as it was. Arguments keep their quotes and special characters; follow the rules of the shell you type in (in cmd, put `&`, `|`, `^` and `%` inside double quotes). In **Git Bash**, write MSVC options with a dash (`cl -nologo`) instead of a slash, because Git Bash turns `/nologo` into a path; `cargo` is not affected.

### The .NET SDK (`dotnet`)

`forgekitcc install dotnet` adds Microsoft's .NET SDK, which has the C# compiler and MSBuild for SDK-style projects. It is a 290 MB download and takes 775 MB on disk (SDK 10.0.405). Use it with **`forgekitcc run dotnet ...`** or in the build console:

- **A plain `dotnet` in a normal terminal may be another one.** If .NET is installed on the PC, `C:\Program Files\dotnet` is in the machine PATH, which Windows always searches before your user PATH. That copy often has no SDK and answers "No .NET SDKs were found", even after `path add`. `status`, `verify` and `path add` warn you when this happens. ForgeKitCC doesn't change the machine PATH.
- **The `DOTNET_` variables exist only there.** They are never set for the user or the machine, because a permanent `DOTNET_ROOT` could stop other .NET programs from finding their runtime. `NUGET_PACKAGES` is not touched: if your project sets it, it is respected.
- **`global.json` is respected.** If a project asks for an SDK that the kit doesn't have, `dotnet` shows its normal error. Install that version with `forgekitcc install dotnet@<version>`, or use a second kit.

See scenario 12 of [GUIDE.md](GUIDE.md) for the steps, including .NET Framework 4.8 projects.

### Rust outside the console (`rust enable`)

`cargo` normally finds the linker and the Windows libraries through an installed Visual Studio. `forgekitcc rust enable` gives it the portable MSVC instead. It writes **one block** into your Cargo configuration (`%CARGO_HOME%\config.toml`, usually `%USERPROFILE%\.cargo\config.toml`), after saving a backup next to it:

```toml
# >>> ForgeKitCC >>> managed by "forgekitcc rust enable|disable"; do not edit by hand
[target.x86_64-pc-windows-msvc]
linker = "D:\\forgekitcc\\msvc\\VC\\Tools\\MSVC\\current\\bin\\Hostx64\\x64\\link.exe"

[env]
LIB = "..."       INCLUDE = "..."       VCINSTALLDIR = "..."   (and the other variables above)
CC = "...\\cl.exe"   CXX = "...\\cl.exe"   AR = "...\\lib.exe"
# <<< ForgeKitCC <<<
```

- `linker` names the kit's `link.exe` by its full path, so neither the PATH nor Git Bash's own `link.exe` (`C:\Program Files\Git\usr\bin`) matters any more.
- `[env]` reaches `rustc`, the linker and build scripts. `CC`, `CXX` and `AR` make crates with C code (`cc` crate: `zstd-sys`, `bzip2-sys`, `unrar`…) use the kit's `cl.exe` and `lib.exe`. The values don't override variables that already exist, so inside the build console the console still wins.
- The block only contains paths with the `current` aliases, so an MSVC update doesn't change it. If you move the ForgeKitCC folder, the block is rewritten the next time you run any `forgekitcc` command.
- Everything else in the file is kept. If your file already has its own `[env]` or `[target.x86_64-pc-windows-msvc]` table, the command stops and prints the lines for you to add by hand, because TOML allows each table only once. A project's own `.cargo/config.toml` is unaffected: Cargo merges it with yours.
- `forgekitcc rust status` says whether the block is active and whether every path in it exists. `forgekitcc verify --full` builds Rust test programs with and without the console (section 7).

**Why `INCLUDE` and `LIB` are not set globally.** They would apply to every compiler on the PC, including a Visual Studio installed later, and they would have to be rewritten on every update. The three ways above give them only to the processes that need them.

**Still not covered.** Tools that insist on finding Visual Studio through `vswhere` or the registry, such as node-gyp and some installers, don't see the portable MSVC. `forgekitcc status` tells you when a Visual Studio is installed, so you know which one those tools will use.

---

## 6. Updates, interrupted downloads and logs

**What you see.** ForgeKitCC first searches the newest versions and shows what it found. The menu asks before it downloads; commands start straight away, so scripts don't stop. Then each tool gets one line, followed by a short summary:

```
Versions found:
 python  3.12.10  up to date  [newest is 3.15.3, kept on 3.12]
 llvm    21.1.4 -> 21.1.5  (1180 MB)
 cmake   4.1.1 -> 4.1.2  (45 MB)

 [1/2] llvm   21.1.5      downloading  612/1180 MB  52%
 [1/2] llvm   21.1.5      done
 [2/2] cmake  4.1.2       done

2 updated, 0 failed.
```

**Interrupted downloads.** If the connection drops, run the same option again. The download resumes where it stopped instead of starting over. MSVC resumes file by file.

**No internet.** ForgeKitCC checks the connection before it starts. Without internet, nothing is changed.

**Safe replacement.** Each tool is downloaded and checked first, and only then does it replace the installed version. If anything fails, the installed version stays as it was. An MSVC update installs the new version next to the old one, points the `current` aliases to it and only then deletes the old one; if a console is still using the old version, it is kept and `forgekitcc clean` removes it later.

**Checksums.** GitHub downloads are verified with their SHA-256 checksum when GitHub provides one. The .NET SDK is always verified with the SHA-512 checksum that Microsoft publishes. A damaged download is deleted automatically and never installed.

**Logs.** Every action is written to `logs\YYYY-MM-DD.log` with full detail: commands, output and errors. When something fails, the screen shows the name of the log file. Logs older than 30 days are deleted automatically. To open the folder, use menu **5 → 3**.

**GitHub limit.** Without signing in, GitHub allows 60 requests per hour, which is plenty for normal use. If you reach the limit, set a `GITHUB_TOKEN` environment variable with a personal access token.

---

## 7. Checking and repairing the installation

When a tool is installed, ForgeKitCC saves a list of its files with their sizes and SHA-256 checksums in `manifests\`.

| Check | What it does | Time |
|---|---|---|
| Quick (`verify`) | Checks that each tool runs, and that every file exists and has the right size. | Seconds |
| Full (`verify --full`) | Also compares the checksum of every file, then builds and runs a test program with clang-cl and with cl. When `rustc` and `cargo` are installed, it also builds two Rust programs (one of them with C code compiled by `cl` and `lib`) twice: with the console environment, and in a clean environment that only has the Cargo block from `rust enable`. It checks that `cargo` used the kit's `link.exe`, `cl.exe` and `lib.exe`. No download is needed. | 1–5 minutes |

If something is damaged, the menu offers to repair it. From the command line, run `forgekitcc repair <tool>`. Both checks also warn about ForgeKitCC entries in your user PATH that are stale (see `path fix`) and tell you when a Visual Studio is installed.

Files that change during normal use are not checked, for example pip packages in `python\Lib\site-packages`. The .NET SDK needs no exceptions: building and installing workloads only add files to its folder, and added files are not a problem for the check.

---

## 8. Configuration (tools.json)

### Pinning versions

`"pin"` limits which versions can be installed. You don't need to edit it by hand: menu **3 → 3** and `forgekitcc install <tool>@<version>` change it for you once the version is installed.

| Value | Result |
|---|---|
| `""` | Always the newest version. |
| `"3.12"` | The newest 3.12.x. |
| `"20"` | The newest LLVM 20.x. |
| `"14.44"` | MSVC 14.44, the last **VS 2022** toolset. |
| `"10.0"` | The newest .NET SDK 10.0.x. |

.NET previews are skipped unless you ask for one by its exact version, for example `dotnet@11.0.100-rc.1.26425.128`.

The defaults pin MSVC to `14.44`, Python to `3.12` and the .NET SDK to `10.0`, the long-term support channel. The other tools track their newest version. `update` and `status` tell you when a pin is holding back a newer version. If you change a pin by hand, the next `update` installs the version it asks for, even if it is older.

> If you clear the MSVC pin, you get the newest toolset, which comes from VS 2026. Projects that require VS 2022 may not accept it.

### Adding a tool

Add an entry to `tools`. This example is for a tool published on GitHub Releases:

```json
{
  "name": "mytool",
  "type": "github",
  "repo": "owner/repository",
  "asset": "^mytool-.*-windows-x64\\.zip$",
  "pin": "",
  "dir": "mytool",
  "subdir": "*",
  "exe": "bin\\mytool.exe",
  "versionArgs": ["--version"],
  "bin": ["bin"]
}
```

| Field | Meaning |
|---|---|
| `name` | Name used in commands. |
| `type` | `github` for GitHub Releases, `nuget` for a NuGet package, or one of the types made for a single tool: `msvc`, `vscode` and `dotnet` (Microsoft's .NET release metadata). |
| `repo` / `package` | GitHub `owner/repository`, or the NuGet package id. |
| `asset` | Regular expression that matches the file to download from GitHub. |
| `pin` | Version prefix to stay on. Empty means the newest version. |
| `dir` | Destination folder. |
| `subdir` | `""` if the archive has no top folder. `"*"` if it has exactly one top folder. Any other value uses that subfolder. |
| `exe` / `versionArgs` | Program and arguments used to read the installed version. |
| `bin` | Folders added to PATH. `""` means the tool folder itself. |
| `optional` | Optional. `true` leaves the tool out of `all` until it is installed by name. |
| `verifyExclude` | Optional. Patterns for files the check should ignore. |

Supported archive formats: `.zip`, `.nupkg`, `.tar.xz`, `.tar.gz` and `.tar.bz2`.

---

## 9. Folder layout

| Item | Purpose |
|---|---|
| `forgekitcc.bat` | Main command. Double-click it to open the menu. |
| `env.bat` | Double-click it to open the build console. |
| `forgekitcc.ps1`, `lib\` | Program code. |
| `tools.json` | Tools and pinned versions. |
| `python\`, `ninja\`, `cmake\`, `llvm\`, `msvc\`, `vscode\`, `dotnet\` | The installed tools. |
| `msvc\VC\Tools\MSVC\<version>`, `msvc\Windows Kits\10\bin|Include|Lib\<version>` | The real MSVC and SDK folders, named as Microsoft names them. |
| `msvc\VC\Tools\MSVC\current`, `msvc\Windows Kits\10\bin|Include|Lib\current` | Aliases (directory junctions) of the active version. Everything ForgeKitCC writes outside its folder uses them, so an update never leaves a stale path behind. They are created without downloading anything the first time you run `verify`, `update` or the build console on an older install. On a drive that can't hold junctions (FAT32, exFAT, network shares) the versioned paths are used instead, and `status` says so. |
| `msvc\version.json`, `msvc\VC\Auxiliary\Build\Microsoft.VCToolsVersion.default.txt` | The installed MSVC and SDK versions. The second file is the one Visual Studio itself ships. |
| `vscode\data\` | VS Code settings and extensions (portable mode). Kept when VS Code is updated. |
| `recent.txt` | Last folder opened in VS Code from the menu. |
| `manifests\` | File lists used by the installation check. |
| `logs\` | Daily logs. |
| `state.json` | Result of the last update check, and the folder ForgeKitCC was last run from (how it notices a move). |
| `_downloads\`, `_tmp_*` | Temporary files. Clean them with `forgekitcc clean`. This also deletes unfinished downloads. |

---

## 10. Limitations

- **Not included:** the Visual Studio IDE and its debugger (VS Code is the optional editor), the MSBuild of Visual Studio (so `.vcxproj` files don't build; the .NET SDK builds SDK-style C# projects and their `.sln` files), MFC, ATL, UWP and C++/CLI.
- **CMake generator:** use the **Ninja** generator. The "Visual Studio 17 2022" generator doesn't work.
- **Tools that require a full Visual Studio:** installers and tools that look for Visual Studio with `vswhere`, such as node-gyp, Qt Creator and some installers, still don't detect it. Run them from the build console or through `forgekitcc run`. See GUIDE.md for each case.
- **Global PATH:** `path add` doesn't include MSVC, because `cl` also needs `INCLUDE` and `LIB`. Compile from the build console, with `forgekitcc run`, or (for Rust) after `rust enable`.
- **.NET SDK:** `forgekitcc run` and the build console also need MSVC to be installed. The kit has one SDK with its own runtime, so it builds programs for older versions such as net8.0, but inside the console it can't run them without that runtime. Updating or repairing `dotnet` replaces its folder, so workloads have to be installed again; ForgeKitCC tells you which ones. It also stops the idle compiler servers that the SDK leaves running after a build, because they would block the replacement; it never touches a build in progress or another copy of .NET. Old C# projects that are not SDK-style, or that need COM references, may still need Visual Studio.
- **Folder name:** the build console passes paths through cmd, which uses the console code page. Spaces and Latin accents work; characters outside that code page don't, and `verify` and `update` warn about it. Keep it short too: the .NET SDK has deep folders, and its install stops with a message when a path would be longer than Windows allows.
- **Distributing programs:** with `/MD`, the default, the target PC needs the *Visual C++ Redistributable*. Build with `/MT` to get a standalone `.exe`.
- **License:** for MSVC, the Visual Studio Build Tools license applies. Personal and academic use are fine; commercial use inside a company may require a Visual Studio license. The Windows build of the .NET SDK comes under the *Microsoft .NET Library* license (`dotnet\LICENSE.txt`), which you accept by using it. ForgeKitCC downloads it from Microsoft and doesn't redistribute it; that license doesn't let you publish the SDK for others to copy, so don't share a kit that contains it.

---

## 11. Uninstalling

1. If you used `rust enable`, run `forgekitcc rust disable`.
2. Run `forgekitcc path remove`, or use menu **5 → 2**.
3. Delete the folder.

Nothing else is left on the system.

---

## 12. Changes

**0.6.0**

- Optional .NET SDK, to build C# projects: `forgekitcc install dotnet`, then `forgekitcc run dotnet build`. It follows the 10.0 channel, and every download is checked with Microsoft's SHA-512.
- `status`, `verify` and `path add` warn when another `dotnet` comes before the kit's one in a normal terminal.

**0.5.3**

- `py`, `pip` and `pip3` now work with the bundled Python, in the build console, with `run` and after `path add`. If the official Python launcher is installed, `py` hands over to it. Existing installs get them on the first `verify`, `update`, `path add` or console, without downloading.

**0.5.2**

- Fixed: a second kit in another folder could take over `rust enable` from the first one when it installed MSVC, or when it was a copy. Now a kit only updates the Cargo configuration it wrote itself, also after a real move, and `rust status` tells you when another kit is the active one.
- Fixed: a second kit offered to change the first kit's PATH entries.

**0.5.1**

- Fixed: with `rust enable`, programs that embed a manifest failed to link outside the build console (`LNK1158: cannot run 'mt.exe'` or `'rc.exe'`). Those two tools are now also placed next to `link.exe`. Existing installs get them on the first `verify`, `update` or console, without downloading.
- `verify --full` now embeds a manifest in its Rust test program, so it covers this case.

**0.5.0**

- Installing and updating first search the newest versions and show them: installed version, new version and download size. The menu asks before it downloads.
- Choose a version, newest or older: menu **3**, option **3**, or `forgekitcc install cmake@4.1`. The tool stays on it until you choose another one or `@latest`.
- `forgekitcc versions` lists the versions you can install.
- `update` and `status` tell you when a pin in `tools.json` is holding back a newer version, and `update` follows a pin to an older version. Before, that needed `repair`.
- VS Code can be pinned too.
- Fixed: installing from Git Bash failed, because Git's `tar` was used instead of the one in Windows.

**0.4.0**

- `forgekitcc run <command>`: runs one command with the build environment from cmd, PowerShell or Git Bash, and returns its exit code.
- `forgekitcc rust enable | disable | status`: `cargo` uses the portable MSVC from any terminal, through one managed block in your Cargo configuration (backup first, user content kept). Visual Studio Build Tools is no longer needed for Rust.
- Stable paths: `current` aliases next to the versioned MSVC and SDK folders, plus `version.json` and `Microsoft.VCToolsVersion.default.txt`. The build console, `run` and the Cargo block use them, so an MSVC update or a move of the folder breaks nothing outside the kit. Existing installs get them on the first `verify`, `update` or console, without downloading.
- MSVC updates install the new version next to the old one and switch the aliases afterwards. A version still in use is kept and removed by `clean`.
- `forgekitcc path fix` and warnings in `status` and `verify` about stale ForgeKitCC entries in the user PATH, and about installed Visual Studio versions.
- `verify --full` also builds Rust test programs, with and without the console, and checks which `link.exe`, `cl.exe` and `lib.exe` were used.
- Spaces and accents in the folder name are supported.

**0.3.0**

- Optional portable VS Code: menu **2** and `forgekitcc code`. It opens with the build environment, keeps its settings and extensions in `vscode\data`, and gets the C/C++ extension on install.
- `code --init` (or the menu prompt) adds build and debug settings for single-file programs.
- The menu gains option 2; the other options move down by one.
- `status` and the "Choose tools" menu show how much disk space each tool uses.

**0.2.0**

- New menu that is short and opens instantly, with submenus.
- Downloads resume after a dropped connection, and ForgeKitCC checks for internet before it starts.
- One status line per tool and a final summary. Added `--verbose` and `--quiet`.
- Daily logs in `logs\`.
- New `verify`, `verify --full` and `repair` commands that check installed files against their manifest.
- The build console sets variables for Rust, pip and CMake.
- The code is split into modules in `lib\`.
- Added GUIDE.md with common scenarios.

**0.1.0** — First version: update, status, env, PATH and doctor.

---

## Credits

- MSVC and the Windows SDK are © Microsoft. They are downloaded with [portable-msvc.py](https://gist.github.com/mmozeiko/7f3162ec2988e81e56d5c4e22cde9977) by Mārtiņš Možeiko.
- The [.NET SDK](https://dotnet.microsoft.com) is © Microsoft and is downloaded from Microsoft's servers.
- [LLVM](https://github.com/llvm/llvm-project), [CMake](https://github.com/Kitware/CMake), [Ninja](https://github.com/ninja-build/ninja) and [Python](https://www.python.org), which comes from the official NuGet package.
