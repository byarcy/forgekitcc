# ForgeKitCC — Usage guide

Step-by-step instructions for common situations. Each scenario stands on its own, so jump to the one you need.

> **Three words used throughout**
> - **Menu**: what opens when you double-click `forgekitcc.bat` or run `forgekitcc`.
> - **Build console**: the console where every tool is ready to use. Open it with menu option **1**, by double-clicking `env.bat`, or by running `forgekitcc env`.
> - **`forgekitcc run`**: runs one command with the same environment, from any terminal, for example `forgekitcc run cmake --build build`.

---

## Scenarios

1. [Install for the first time](#1-install-for-the-first-time)
2. [Build a CMake project](#2-build-a-cmake-project)
3. [Build a project that has CMake presets](#3-build-a-project-that-has-cmake-presets)
4. [Compile a single file](#4-compile-a-single-file)
5. [Make a release build to share](#5-make-a-release-build-to-share)
6. [Use it on a PC without internet](#6-use-it-on-a-pc-without-internet)
7. [Slow or unstable connection](#7-slow-or-unstable-connection)
8. [Keep updates under control](#8-keep-updates-under-control)
9. [Python and pip packages](#9-python-and-pip-packages)
10. [Rust without Visual Studio, and other tools that need MSVC](#10-rust-without-visual-studio-and-other-tools-that-need-msvc)
11. [Work in VS Code](#11-work-in-vs-code)
12. [Build a C# project](#12-build-a-c-project)
13. [Use it from scripts](#13-use-it-from-scripts)
14. [Something stopped working](#14-something-stopped-working)
15. [Move or upgrade ForgeKitCC](#15-move-or-upgrade-forgekitcc)

---

## 1. Install for the first time

**You need:** Windows 10 (1803 or newer) or Windows 11, about 4 GB of free space, and internet.

1. Extract the `forgekitcc` folder to a short path, such as `D:\forgekitcc`. Spaces and accents are fine.
2. Double-click `forgekitcc.bat`.
3. Press **3** (Install / update), then **1** (Update all). It shows the versions it found; press **y** to download them.
4. When asked, press **y** to accept the Visual Studio Build Tools license.
5. Wait. Each tool shows one line and ends with `done`. The first install downloads 2–3 GB.
6. Press **4** (Check installation), then **2** (Full check + test build). You should see `test build ok` for both `clang-cl` and `cl`.

**Optional:** to run `forgekitcc` from any console, press **5** (Settings), then **1** (Add to PATH), and open a new console.

---

## 2. Build a CMake project

1. Open the build console.
2. Go to the project folder:
   ```
   cd D:\projects\myproject
   ```
3. Configure and build. With clang-cl:
   ```
   cmake -S . -B build -DCMAKE_C_COMPILER=clang-cl -DCMAKE_CXX_COMPILER=clang-cl
   cmake --build build
   ```
   With MSVC:
   ```
   cmake -S . -B build -DCMAKE_C_COMPILER=cl -DCMAKE_CXX_COMPILER=cl
   cmake --build build
   ```
4. The program is inside `build\`.

**Good to know**

- The build console already selects the Ninja generator, so you don't need `-G Ninja`.
- Use a different build folder for each compiler, such as `build-clang` and `build-msvc`. CMake can't switch compilers inside an existing build folder.
- After changing `CMakeLists.txt`, running `cmake --build build` is enough, because CMake reconfigures by itself.

---

## 3. Build a project that has CMake presets

If the project has a `CMakePresets.json` file:

1. Open the build console in the project folder.
2. See which presets the project offers:
   ```
   cmake --list-presets
   ```
3. Pick one that targets Windows and uses Ninja, then build it:
   ```
   cmake --preset <name>
   cmake --build --preset <name>
   ```

- If the project has no build presets, `cmake --build --preset` fails. Run `cmake --build <folder>` instead, using the build folder the configure preset created.
- If a preset uses a "Visual Studio" generator, it won't work. Choose a Ninja preset, or configure the project yourself as in scenario 2.

---

## 4. Compile a single file

For quick tests, you don't need CMake. In the build console, run:

```
cl /EHsc /std:c++20 hello.cpp
hello.exe
```

or:

```
clang-cl /EHsc /std:c++20 hello.cpp
hello.exe
```

Useful flags:

| Flag | Meaning |
|---|---|
| `/O2` | Optimize for speed. |
| `/W4` | More warnings. |
| `/Zi` | Debug information. |
| `/MT` | Standalone `.exe`, with no runtime DLLs needed. |
| `/Fe:name.exe` | Output file name. |

---

## 5. Make a release build to share

1. Configure in Release mode with the static runtime:
   ```
   cmake -S . -B build-release -DCMAKE_BUILD_TYPE=Release -DCMAKE_MSVC_RUNTIME_LIBRARY=MultiThreaded
   cmake --build build-release
   ```
2. Copy the `.exe` from `build-release`, plus any files your program loads.

With `MultiThreaded` (`/MT`), the `.exe` runs on any Windows PC. If you build with the default (`/MD`), the other PC needs the *Microsoft Visual C++ Redistributable* (x64).

---

## 6. Use it on a PC without internet

ForgeKitCC only needs internet to install and update.

**Prepare (on a PC with internet):**
1. Install everything as in scenario 1.
2. Run the full check: menu **4 → 2**.
3. Optionally, free space with menu **5 → 4** (Clean temp files).
4. Copy the whole `forgekitcc` folder to a USB drive or external disk.

**Use (on the offline PC):**
1. Copy the folder to the disk, for example `D:\forgekitcc`. Running it from the USB drive also works, but builds are slower.
2. Double-click `env.bat` and build as usual.
3. Optionally, use menu **5 → 1** to add it to PATH on that PC.

The menu and the build console never wait for the network. The weekly update check skips silently when there is no connection.

---

## 7. Slow or unstable connection

- **Connection lost during an update.** The tool shows `FAILED: connection lost`. When the connection returns, choose the same option again. The download resumes where it stopped.
- **Update only part of it.** Use menu **3 → 2** (Choose tools) and pick one tool at a time, for example the smaller ones first.
- **No internet at all.** ForgeKitCC says so and changes nothing.
- **See what it is doing.** From a console, run `forgekitcc update --verbose`.
- **See what went wrong.** The error line names the log file. Open the folder with menu **5 → 3**.

Approximate download sizes: Python 15 MB, Ninja 0.3 MB, CMake 45 MB, LLVM 1.2 GB, MSVC and the Windows SDK about 1 GB, .NET SDK (optional) 290 MB.

---

## 8. Keep updates under control

- **See what is new without changing anything:** `forgekitcc status`.
- **Update one tool:** `forgekitcc update cmake`.
- **See which versions exist:** `forgekitcc versions cmake` lists the newest of each series. Add `--all` to see every one.
- **Install an older version:** in the menu, press **3** (Install / update), then **3** (Choose a version), and pick the tool and the version. Or run `forgekitcc install cmake@4.0.5`. The tool stays on that version when you update the others.
- **Stay on a series:** `forgekitcc install llvm@20` installs the newest 20.x and keeps getting its updates, but not 21.
- **Go back to the newest:** choose **Newest** in the same menu, or run `forgekitcc update cmake@latest`.
- **Stay on Visual Studio 2022:** keep the MSVC pin at `"14.44"`, which is the default. `forgekitcc install msvc@14.44` brings it back.

If the download fails, the tool and its settings stay as they were. ForgeKitCC saves your choice as `"pin"` in `tools.json`.

Not every combination works: recent MSVC versions reject an LLVM that is too old (`STL1000`). After going back to an older version, run the full check.

---

## 9. Python and pip packages

The bundled Python works inside the build console, or in every console after **Add to PATH**.

- **Install a package:** `pip install <package>`, `py -m pip install <package>` or `python -m pip install <package>`. All three use the same Python.
- **One environment per project:** run `py -m venv .venv` in the project and then `.venv\Scripts\activate`. Its packages stay in the project, and `py` and `pip` use that environment while it is active.
- **Packages with C/C++ code** (they compile when installed): run pip from the build console. It uses the portable MSVC automatically.
- **Without opening ForgeKitCC:** after `forgekitcc path add`, any new terminal can use the tools below. Terminals and editors that were already open must be closed and opened again.

  | Works in any new terminal | Needs the build console or `forgekitcc run` |
  |---|---|
  | `py`, `python`, `pip` | `cl`, `link`, `lib`, `rc` |
  | `cmake`, `ninja`, `clang` (the commands start) | Compiling C/C++ with them, because it needs the MSVC and Windows SDK paths |
  | `cargo`, after `forgekitcc rust enable` | |

  If `pip` says that Visual C++ is missing, the package has to be compiled: use `forgekitcc run py -m pip install <package>`.
- **Updating Python** keeps your packages, because they are reinstalled into the new version.
- **IDEs and editors** don't detect this Python on their own. Give them the path `D:\forgekitcc\python\python.exe`. In VS Code, run *Python: Select Interpreter*, then choose *Enter interpreter path*.
- **Not included:** tkinter and IDLE. If you need them, install the regular Python from python.org.

---

## 10. Rust without Visual Studio, and other tools that need MSVC

Many tools say they need *"the Visual Studio C++ tools and the Windows SDK"*. ForgeKitCC includes both. Rust is fully covered; for the rest, see the end of this scenario.

**Rust: the three ways**

| You want | Do this |
|---|---|
| `cargo build` in any terminal, VS Code, rust-analyzer… without thinking about it | `forgekitcc rust enable` once. Check it with `forgekitcc rust status`. |
| A script or a task that builds | `forgekitcc run cargo build --release` |
| To work by hand | Open the build console and use `cargo` there. |

With `rust enable`, cargo uses the kit's `link.exe`, `cl.exe` and `lib.exe` (crates with C code, such as `zstd-sys`, `bzip2-sys` or `unrar`, build too). Visual Studio Build Tools can be uninstalled afterwards: run `forgekitcc verify --full` first, and after the uninstall run it again. Its Rust lines must say `ok` both times.

**Install rustup on a PC without Visual Studio**

`rustup-init.exe` checks for Visual Studio and, if it finds none, offers to install it. Either of these avoids that:

1. Run the installer through ForgeKitCC, so it finds the portable MSVC: `forgekitcc run rustup-init.exe`. It installs the `x86_64-pc-windows-msvc` toolchain as usual.
2. Or run `rustup-init.exe -y`, which skips the question (it prints a warning and continues), then run `forgekitcc rust enable`.

If rustup is already installed, keep it: nothing is duplicated. ForgeKitCC never installs Rust itself.

**Check what cargo is really using**

```
forgekitcc rust status
cargo build -vv
```

`rust status` lists the linker path in the block and warns when a Visual Studio is installed. With `-vv`, build scripts of crates with C code print the `cl.exe` they run. To see the linker, run `cargo rustc -- --print link-args` on a binary crate.

**Git Bash.** Git ships its own `link.exe` in `C:\Program Files\Git\usr\bin`, which comes first on the PATH in Git Bash and is not a linker. After `rust enable` it doesn't matter, because the block names the kit's `link.exe` by its full path. In the build console it doesn't matter either, because the kit's folder comes first. Also, Git Bash turns `/nologo` into a path: write `cl -nologo`.

**Python packages with C code:** see scenario 9.

**node-gyp (Node.js native modules):** run `npm install` from the build console or with `forgekitcc run npm install`. Some node-gyp versions insist on finding Visual Studio through `vswhere` and fail anyway. In that case, the full Visual Studio Build Tools installer is the reliable option. The same goes for other installers that use `vswhere` or the registry: ForgeKitCC does not register a fake Visual Studio, because that is fragile and would confuse every tool on the PC.

**General rule:** if a tool can't find the compiler, start it from the build console or through `forgekitcc run`.

---

## 11. Work in VS Code

ForgeKitCC can install a portable VS Code. It needs no installer and no admin rights, and its settings and extensions stay in `vscode\data`.

**First time**
1. In the menu, press **2** (Open VS Code). It offers to install VS Code (about 120 MB) together with the Microsoft C/C++ extension.
2. Choose your project folder.
3. When asked, press **y** to add build and debug settings. This creates `.vscode\tasks.json` and `.vscode\launch.json` and never overwrites existing files.

**Every day**
- Menu **2**, choose the folder. Or, from any console: `forgekitcc code D:\path\to\project`. Inside the build console, `code .` also works.
- Open a `.cpp` or `.c` file and press **Ctrl+Shift+B** to build it with `cl`. Use *Terminal → Run Task → build (clang-cl)* to build it with clang-cl.
- Press **F5** to build and debug the open file. Set breakpoints by clicking left of the line numbers.

These settings build **one file** into a program with the same name, which fits exercises and small programs. For projects with several files, use CMake:

1. Install the **CMake Tools** extension and choose the kit **[Unspecified]**. It uses the compilers from the environment. To force one, add this to `.vscode/settings.json`:
   ```json
   {
     "cmake.generator": "Ninja",
     "cmake.configureSettings": { "CMAKE_CXX_COMPILER": "clang-cl", "CMAKE_C_COMPILER": "clang-cl" }
   }
   ```
2. For accurate code completion, add `-DCMAKE_EXPORT_COMPILE_COMMANDS=ON` when you configure, and point the C/C++ extension to `build/compile_commands.json`.

**Your own VS Code.** If VS Code is already installed on the PC, start it from the build console (`code .`) so it sees the compilers. Opened from the Start menu, it won't find them.

**If `cl` is not found inside VS Code**, another VS Code window was already open without the build environment, and new windows join it. Close every VS Code window and open it again from ForgeKitCC.

**Updates.** VS Code is updated with the other tools (menu **3**). Its own update check is turned off, because ForgeKitCC handles it.

---

## 12. Build a C# project

The .NET SDK is optional. Install it once (290 MB download, 775 MB on disk):

```
forgekitcc install dotnet
```

**Build and run.** In the project folder:

```
forgekitcc run dotnet build
forgekitcc run dotnet run
```

To start a new project: `forgekitcc run dotnet new console -o hello`. In the build console, type the same commands without `forgekitcc run`.

**.NET Framework 4.8 and WPF.** The SDK builds these projects too, if they are SDK-style (the `.csproj` starts with `<Project Sdk="Microsoft.NET.Sdk">`). They need the reference assemblies of .NET Framework, which come from the NuGet package `Microsoft.NETFramework.ReferenceAssemblies`; ForgeKitCC doesn't include it. The SDK adds the package to SDK-style projects by itself, and the first build downloads it. Writing it in the project, as here, does the same and lets you choose its version:

```xml
<Project Sdk="Microsoft.NET.Sdk">
  <PropertyGroup>
    <OutputType>WinExe</OutputType>
    <TargetFramework>net48</TargetFramework>
    <UseWPF>true</UseWPF>
  </PropertyGroup>
  <ItemGroup>
    <PackageReference Include="Microsoft.NETFramework.ReferenceAssemblies" Version="1.0.3" PrivateAssets="all" />
  </ItemGroup>
</Project>
```

If the build says `MSB3644: The reference assemblies for .NETFramework,Version=v4.8 were not found`, the project has turned that off (`AutomaticallyUseReferenceAssemblyPackages`) or is not SDK-style: add the `PackageReference` yourself. To run a net48 program, the PC needs .NET Framework 4.8, which Windows 11 and recent Windows 10 versions include.

**Good to know**

- **Write `forgekitcc run dotnet`, not just `dotnet`,** in a normal terminal. If the PC has a `C:\Program Files\dotnet` folder, Windows finds that one first, and it may have no SDK. `forgekitcc status` warns you.
- **Another SDK version:** `forgekitcc versions dotnet` lists them, and `forgekitcc install dotnet@9.0` changes the kit's one. If a project has a `global.json` that asks for an SDK you don't have, `dotnet` says which one it needs. To keep both versions, use a second kit (scenario 15).
- **NuGet packages** go to `%USERPROFILE%\.nuget\packages`, as usual. Set `NUGET_PACKAGES` to use another folder.
- **Workloads** (`forgekitcc run dotnet workload install ...`) are stored inside `dotnet\`. Install them again after updating or repairing the SDK.

---

## 13. Use it from scripts

Every command returns exit code `0` on success and `1` on failure. `forgekitcc run` returns the exit code of the command it ran.

```bat
@echo off
call D:\forgekitcc\forgekitcc.bat update --quiet --accept-license || exit /b 1
call D:\forgekitcc\forgekitcc.bat run cmake -S . -B build -DCMAKE_BUILD_TYPE=Release || exit /b 1
call D:\forgekitcc\forgekitcc.bat run cmake --build build || exit /b 1
```

Or load the environment once with `call D:\forgekitcc\forgekitcc.bat env` and call the tools directly afterwards.

- `run` works the same from PowerShell (`forgekitcc run cargo test`) and Git Bash. IDE tasks and agents that open their own terminal can use it instead of the build console.
- `--quiet` prints only errors and the summary, and the log keeps everything.
- `--accept-license` avoids the license question, so the script doesn't stop.
- `forgekitcc verify` is a quick check you can run before a build.

---

## 14. Something stopped working

Work through these steps in order:

1. **Look at the menu header.** A tool marked `missing` or `broken` points to the problem.
2. **Quick check:** menu **4 → 1**. It lists missing or changed files and offers to repair them.
3. **Full check:** menu **4 → 2**. It also builds a test program, which shows whether the compilers really work.
4. **Repair a tool:** accept the repair offer, or run `forgekitcc repair <tool>`.
5. **Read the log:** menu **5 → 3**. Each line has the time and the step, and errors are marked `[ERROR]`.

| Message | What to do |
|---|---|
| `STL1000: Unexpected compiler version` | LLVM is too old for this MSVC. Run `forgekitcc update llvm`. |
| CMake can't find `cl` or `clang-cl` | You aren't in the build console. Open it with menu **1**, or prefix the command with `forgekitcc run`. |
| `cannot open file 'kernel32.lib'` (cargo) | cargo found a `link.exe` but no `LIB`. Run `forgekitcc rust enable`, or build from the build console. |
| `LNK1158: cannot run 'mt.exe'` or `'rc.exe'` (cargo) | An install from before 0.5.1. Run `forgekitcc verify` once. |
| `linker 'link.exe' not found` (cargo) | Same cause. Run `forgekitcc rust enable`. |
| `'stdio.h' file not found` | The compiler has no `INCLUDE`. Start the program from the build console or through `forgekitcc run`. |
| `rust status` says paths are missing | MSVC was repaired or the folder moved on a drive without aliases. Run `forgekitcc rust enable` again. |
| `cannot replace '...'` | A console or program is using that tool. Close it and try again. |
| `The previous MSVC version is still in use` | The update succeeded; the old version is deleted by `forgekitcc clean` once no console uses it. |
| `MSVC 14.44 is no longer offered` | Microsoft removed that version. Run `forgekitcc versions msvc --all` and choose another one. |
| `version ... was not found` | That version doesn't exist or has no Windows build. See `forgekitcc versions <tool> --all`. |
| `GitHub refused the request (rate limit)` | Wait an hour, or set the `GITHUB_TOKEN` variable. |
| `license not accepted` | Run the update again and answer **y**. |
| `'py' is not recognized` or `'pip' is not recognized` | Run `forgekitcc path add` and open a new console. |
| `No .NET SDKs were found` | A plain `dotnet` found another copy. Use `forgekitcc run dotnet ...` (scenario 12). |
| `A compatible .NET SDK was not found` | The project's `global.json` asks for another version. Install it with `forgekitcc install dotnet@<version>`. |
| `MSB3644` (.NET Framework reference assemblies) | Add the NuGet package `Microsoft.NETFramework.ReferenceAssemblies` to the project (scenario 12). |
| `'forgekitcc' is not recognized` | Run it from its folder, or use menu **5 → 1** and open a new console. |

---

## 15. Move or upgrade ForgeKitCC

**Move the folder:**
1. Move the folder.
2. In the new location, run `forgekitcc path fix` (or accept the offer that `status` makes). It rewrites the ForgeKitCC entries in your user PATH; nothing else in the PATH changes.
3. That's all: the `current` aliases inside `msvc\` are retargeted and the Cargo block from `rust enable` is rewritten automatically the first time any `forgekitcc` command runs from the new place.

**Use a second kit**, for example for a project that needs another CMake or MSVC version: extract the release zip into another folder and install what you need there. It doesn't change the first kit, your PATH or your Cargo configuration. `cargo` keeps using the kit where you last ran `forgekitcc rust enable`; to use the second one for a single command, prefix it with that kit's `forgekitcc run`.

**Upgrade ForgeKitCC itself:**
1. Extract the new version over the old folder, replacing `forgekitcc.bat`, `forgekitcc.ps1`, `env.bat` and the `lib\` folder.
2. Keep your `tools.json` if you changed it. Compare it with the new one for added tools.
3. The installed tools stay in place, so nothing is downloaded again.
4. Run the quick check. If a tool shows "no manifest", repair it once to create the manifest. Coming from 0.3.0 or older, this first check also creates the `current` aliases and version files inside `msvc\`.
