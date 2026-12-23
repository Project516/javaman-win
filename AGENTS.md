# javaman-win

javaman-win is a native Windows port of SDKMAN. It is a PowerShell module that talks to the SDKMAN API (`https://api.sdkman.io/2`, platform `windowsx64`) and gives the same `sdk` command in PowerShell, cmd, Git Bash and MSYS2. User docs are in [README.md](README.md).

## Principles

- **Match SDKMAN.** Same commands, aliases, messages where practical, `~/.sdkman` layout and `.sdkmanrc` format. When behavior is unclear, read upstream `sdkman-cli/src/main/bash` and do what it does.
- **No dependencies beyond Windows 10 1803.** Windows PowerShell 5.1, `curl.exe` and `tar.exe` only. No modules from the gallery, no admin rights.
- **Works in every terminal.** The default version is a directory junction (`candidates/<name>/current`), and the user `PATH` and `<NAME>_HOME` point at it. Do not add a feature that works only in PowerShell without a cmd and bash answer.

## Hazards

1. **Testing against a real install.** Always set `SDKMAN_DIR` to a throwaway folder before importing the module. Without it the module uses `~/.sdkman`, which on Linux is the developer's real SDKMAN.
2. **Deleting through a junction.** Remove links with `[IO.Directory]::Delete($path)` (the `Remove-Link` helper). `Remove-Item -Recurse` on a junction in Windows PowerShell 5.1 can delete the target's contents.
3. **Breaking the user PATH.** Read and write `HKCU\Environment\Path` raw, as `REG_EXPAND_SZ`. `[Environment]::SetEnvironmentVariable('Path', ..., 'User')` expands `%VARS%` and writes `REG_SZ`.
4. **PowerShell 5.1 syntax.** No `??`, ternaries, `&&` or `$IsWindows`. Keep `.ps1` and `.psm1` files ASCII, because 5.1 reads BOM-less files as ANSI.
5. **Line endings.** `bin/sdk` and `*.sh` must stay LF and `*.cmd` CRLF. `.gitattributes` enforces it.
6. **Replacing a running batch file.** cmd reads a batch file by byte offset while it runs, and `sdk selfupdate` can replace it. Keep `bin/sdk.cmd` under 123 bytes, where the v0.1.0 shim resumes, and put nothing after the PowerShell line in `src/javaman/sdk.cmd`.

## Layout

- `src/javaman/` is the module. Every command is an `Invoke-*` function, and `sdk` dispatches to them.
- `bin/` holds the shims that `install.ps1` copies to `%SDKMAN_DIR%\bin`: `sdk.ps1` (PowerShell, in-process), `sdk.cmd` (cmd), `sdk` (Git Bash and MSYS2). `bin/sdk.cmd` only starts `src/javaman/sdk.cmd`, which runs `sdk.ps1` and then the batch file it writes to `SDKMAN_ENV_FILE`, so `sdk use` changes the cmd window. The profiles load `sdkman-init.ps1` (PowerShell auto env through `LocationChangedAction`, or a `prompt` wrapper in 5.1, which lacks it) and `sdkman-init.sh` (bash PATH setup, in-shell `sdk use` and `sdk env`, and auto env through `PROMPT_COMMAND`).
- `install.ps1` is also the updater: `sdk selfupdate` downloads it and runs it with `-Update`. It writes only files that changed. `JAVAMAN_SOURCE` overrides the download base URL, for example `file:///C:/src/javaman-win` to test an update from a clone.
- `UPSTREAM` records the upstream commits this port was last compared against.

## Verifying

- `pwsh -File tests/smoke.ps1` runs install, use, default, env, auto env, offline mode and uninstall against the live API in a temp `SDKMAN_DIR`. On Linux, put `bsdtar` on `PATH` as `tar` first, because GNU tar cannot read zip files.
- CI (`.github/workflows/windows.yml`, step scripts in `tests/ci/`) runs the smoke test in both PowerShell editions, then installs and drives `sdk` from cmd, Git Bash, MSYS2 and PowerShell on a Windows runner.
- Registry, junction and shim behavior can only be checked on Windows. Run the smoke test there in both `powershell` and `pwsh`, run `sdk` once from cmd and Git Bash, and run `sdk selfupdate` with `JAVAMAN_SOURCE` pointing at the clone. `bin/sdkman-init.sh` also runs in bash on Linux, where it skips `cygpath`.
- `tools/upstream-check.sh` lists upstream CLI commits since `UPSTREAM` and any Windows post-install hook that does more than extract an archive. Review the output, port what matters, then update `UPSTREAM`.

## Pull requests

Use Conventional Commits. Keep one change per PR, and say in the body which shells were tested.
