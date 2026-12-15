# VODKA GTX

If you want to build `target/release/vodka.exe` and `target/shader-replace` (including `gtx-miss/`), run:

```bash
cargo build --release -p larp
```

Or build the full portable package automatically:

```powershell
.\scripts\build-release.ps1 -AllowDirty -SkipInstaller
```

To install manually from `cargo build --release -p larp`, copy:
1. `target\release\vodka.exe` into your release/game folder.
2. Everything from `target\shader-replace\` (both the `.dxil`/`.views`/`.interface` files AND the `target\shader-replace\gtx-miss\` subfolder!) into the `shader-replace\` folder next to `vodka.exe`.
3. Launch using `run-vodka-gtx.bat`.
