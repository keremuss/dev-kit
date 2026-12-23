# Contributing

## Add an app

1. Find its exact id: `winget search <name>`, then `winget show --id <Id> --exact`.
2. Add one line to `catalog.json`:

   ```json
   {"id":"my-app","name":"My App","category":"terminal","wingetId":"Vendor.MyApp"}
   ```

   - `id`: lowercase letters, digits and hyphens. It is stored in people's lists, so it never changes later.
   - `category`: `editors`, `languages`, `terminal`, `cloud`, `network`, `ai`, `databases` or `daily`.
   - `note` (optional): `reboot`, `defaultPassword` or `noPassword`.
   - `track` (only if the winget id contains the major version): `{"prefix":"Vendor.App.","current":3,"suffix":"","step":1}`. The weekly audit uses it to find newer versions.
3. Open a pull request and say whether you installed the app with DevKit. The maintainer can also try it on a clean Windows with the **Apps** workflow.

The app must install silently, must accept being installed by an administrator, and must be useful to developers, at work or on a freshly formatted PC.

## Change the code

Needs Windows PowerShell 5.1 and two modules:

```powershell
Install-Module Pester -RequiredVersion 5.7.1 -Scope CurrentUser -Force -SkipPublisherCheck
```

```powershell
Install-Module PSScriptAnalyzer -RequiredVersion 1.25.0 -Scope CurrentUser -Force
```

- Run all tests: `powershell -ExecutionPolicy Bypass -File tools/test.ps1`. One area: add `-Name Ui,List`.
- Open the window: build first, then `powershell -ExecutionPolicy Bypass -File dist/devkit.ps1`.
- Keep `.ps1` and `.xaml` files ASCII. Texts belong in both `src/strings.en.json` and `src/strings.tr.json`.
- Write the failing test first.

The parts and their duties are described in the [design](docs/superpowers/specs/2026-12-23-devkit-design.md).
