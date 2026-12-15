//! Exports the two data symbols the D3D12 loader reads to pick the Agility
//! SDK's runtime (`src/agility.rs`), and compiles the replacement shaders.
//!
//! The replacement shaders (`shaders/replace/`, its `README.md`) are loaded
//! by the layer from `target/shader-replace/`, compiled. They are compiled
//! here so that no build of the program leaves them out or behind their
//! sources: each `<16 hex>.<stage>.hlsl` into `<16 hex>.<stage>.dxil` when
//! that is missing or older than the source or than any include (`*.hlsli`,
//! `*.h` under `shaders/`); and a `.views` or `.interface` file beside a
//! source is copied beside the output. A file that fails, or is misnamed,
//! fails the build.
//!
//! The compiler is dxc: the one `DXC` names, else on a Windows host the
//! newest of the Windows Kits, else `dxc` on the path. Flags: `-O3` (dxc's
//! default, stated), plus a separate -Od tiled-shadow variant for affected
//! Blackwell drivers. Validation is on and also writes the container's hash
//! (native D3D12 refuses a container without one outside developer mode);
//! `-Qstrip_reflect` drops the reflection part, which no runtime reads.
//!
//! The script runs again when anything under `shaders/` changes, and when
//! the output folder does: a compiled file taken out of it (to see a fault
//! go with a replacement) is put back by the next build. A build that
//! wrote into that folder is therefore followed by one more run of the
//! script, which writes nothing.

use std::path::{Path, PathBuf};
use std::process::Command;
use std::time::SystemTime;

#[path = "build_support/shader_output.rs"]
mod shader_output;

fn main() {
    println!("cargo:rerun-if-changed=build.rs");
    println!("cargo:rerun-if-changed=build_support/shader_output.rs");
    if std::env::var("CARGO_CFG_TARGET_ENV").as_deref() == Ok("msvc") {
        println!("cargo:rustc-link-arg-bins=/EXPORT:D3D12SDKVersion,DATA");
        println!("cargo:rustc-link-arg-bins=/EXPORT:D3D12SDKPath,DATA");
    }
    replacements();
    build_id();
}

/// Embeds `VODKA_BUILD_ID` (set by `scripts/build-release.ps1` to the commit
/// and a per-build nonce; `dev` otherwise) as `BUILD_ID` in `main.rs`. The
/// release script looks for that exact text in the executable it packages,
/// so it cannot ship an executable left over from an earlier build.
fn build_id() {
    println!("cargo:rerun-if-env-changed=VODKA_BUILD_ID");
    let id = std::env::var("VODKA_BUILD_ID").ok().filter(|v| !v.is_empty());
    println!("cargo:rustc-env=VODKA_BUILD_ID={}", id.as_deref().unwrap_or("dev"));
}

/// A replacement's stage names and dxc's target profiles.
const STAGES: [(&str, &str); 4] = [("compute", "cs_6_6"), ("pixel", "ps_6_6"), ("vertex", "vs_6_6"), ("mesh", "ms_6_6")];

/// The target profile of a file named `<16 hex>.<stage>` (without its
/// extension); `None` for any other name.
fn profile(name: &str) -> Option<&'static str> {
    let (hash, stage) = name.split_once('.')?;
    if hash.len() != 16 || !hash.bytes().all(|b| b.is_ascii_digit() || (b'a'..=b'f').contains(&b)) {
        return None;
    }
    STAGES.iter().find(|(s, _)| *s == stage).map(|(_, p)| *p)
}

fn modified(path: &Path) -> Option<SystemTime> {
    std::fs::metadata(path).and_then(|m| m.modified()).ok()
}

/// The newest include under `dir`, by modification time.
fn newest_include(dir: &Path, newest: &mut Option<SystemTime>) {
    for entry in std::fs::read_dir(dir).into_iter().flatten().flatten() {
        let path = entry.path();
        if path.is_dir() {
            newest_include(&path, newest);
        } else if matches!(path.extension().and_then(|e| e.to_str()), Some("hlsli" | "h")) {
            *newest = (*newest).max(modified(&path));
        }
    }
}

fn dxc() -> PathBuf {
    if let Some(named) = std::env::var_os("DXC").filter(|d| !d.is_empty()) {
        return named.into();
    }
    #[cfg(windows)]
    {
        let kits = Path::new(r"C:\Program Files (x86)\Windows Kits\10\bin");
        let mut found: Vec<PathBuf> = std::fs::read_dir(kits)
            .into_iter()
            .flatten()
            .flatten()
            .map(|version| version.path().join("x64").join("dxc.exe"))
            .filter(|exe| exe.is_file())
            .collect();
        found.sort();
        if let Some(newest) = found.pop() {
            return newest;
        }
    }
    "dxc".into()
}

/// One file compiled; written beside the output and renamed, so a reader
/// never sees half a file, and on failure the old output stays.
fn compile(dxc: &Path, from: &Path, to: &Path, include_dir: &Path, profile: &str, opt: &str) -> Result<(), String> {
    let part = to.with_extension("dxil.part");
    let run = Command::new(dxc)
        .args(["-nologo", "-T", profile, "-E", "main", "-HV", "2021", opt, "-Qstrip_reflect"])
        .arg("-I")
        .arg(include_dir)
        .arg(from)
        .arg("-Fo")
        .arg(&part)
        .output()
        .map_err(|e| format!("dxc ({}) did not start: {e}; name the compiler in DXC", dxc.display()))?;
    if !run.status.success() {
        return Err(format!("{}:\n{}", from.display(), String::from_utf8_lossy(&run.stderr)));
    }
    std::fs::rename(&part, to).map_err(|e| format!("{}: {e}", to.display()))
}

/// The loader checks beside the executable and two directories above it.
/// Only the usual `target/<triple>/<profile>` layout reaches the packager's
/// shader folder that way. Stage the same files beside other Cargo builds.
fn stage_replacements(out: &Path, built: &[PathBuf], gtx_built: &[PathBuf]) {
    let cargo_out = PathBuf::from(std::env::var_os("OUT_DIR").expect("Cargo sets OUT_DIR"));
    // <profile>/build/larp-<hash>/out
    let Some(bin) = cargo_out.ancestors().nth(2)
        .filter(|p| p.ends_with("build")).and_then(Path::parent) else {
        println!("cargo:warning=Cannot locate the profile folder from {}", cargo_out.display());
        return;
    };
    if bin.ancestors().nth(2) == out.parent() {
        return;
    }
    let dir = bin.join("shader-replace");
    println!("cargo:rerun-if-changed={}", dir.display());
    let stage = |dir: &Path, files: &[PathBuf]| {
        if !shader_output::stage(dir, files).unwrap_or_else(|e| panic!("{}: {e}", dir.display())) {
            println!("cargo:warning=Leaving custom shader folder intact: {}", dir.display());
            return false;
        }
        true
    };
    if stage(&dir, built) {
        let sidecar = out.join("nvidia-od").join("191ecaed66eea3b1.compute.dxil");
        if sidecar.is_file() {
            stage(&dir.join("nvidia-od"), &[sidecar]);
        }
        if !gtx_built.is_empty() {
            stage(&dir.join("gtx"), gtx_built);
        }
    }
}

// The output directory is locked across builds. Within a build every job
// owns a distinct destination (and staging file). Limit parallel DXC memory
// use even on large machines, and keep cargo -j1 serial.
fn compile_pending(jobs: Vec<(PathBuf, PathBuf, &str, &str)>, include_dir: &Path, failed: &mut Vec<String>) {
    if jobs.is_empty() {
        return;
    }
    let compiler = dxc();
    let workers = std::env::var("NUM_JOBS")
        .ok()
        .and_then(|v| v.parse::<usize>().ok())
        .unwrap_or(1)
        .clamp(1, 4)
        .min(jobs.len());
    let queue = std::sync::Mutex::new(jobs.into_iter());
    let worker = || {
        std::iter::from_fn(|| queue.lock().unwrap().next())
            .filter_map(|(from, to, profile, opt)| compile(&compiler, &from, &to, include_dir, profile, opt).err())
            .collect::<Vec<_>>()
    };
    std::thread::scope(|scope| {
        let others: Vec<_> = (1..workers).map(|_| scope.spawn(worker)).collect();
        failed.extend(worker());
        for handle in others {
            failed.extend(handle.join().unwrap());
        }
    });
    failed.sort_unstable();
}

fn replacements() {
    let repo = Path::new(env!("CARGO_MANIFEST_DIR")).ancestors().nth(2).unwrap();
    let shaders = repo.join("shaders");
    let sources = shaders.join("replace");
    let out = repo.join("target").join("shader-replace");
    println!("cargo:rerun-if-changed={}", shaders.display());
    println!("cargo:rerun-if-changed={}", out.display());
    println!("cargo:rerun-if-env-changed=DXC");
    let Ok(entries) = std::fs::read_dir(&sources) else {
        return;
    };
    let mut files: Vec<PathBuf> = entries.flatten().map(|e| e.path()).collect();
    files.sort();
    std::fs::create_dir_all(&out).unwrap_or_else(|e| panic!("{}: {e}", out.display()));
    // Debug, release and cross-target builds share this output, even with
    // separate Cargo target directories. Serialize the freshness check and
    // publication so another build cannot rename the same DXC staging file.
    let guard = std::fs::File::options().create(true).truncate(false).read(true).write(true)
        .open(repo.join("target").join("shader-replace.lock"))
        .expect("open shader replacement build lock");
    guard.lock().expect("lock shader replacement outputs");
    let mut include = None;
    newest_include(&shaders, &mut include);
    let mut jobs = Vec::new();
    let mut failed: Vec<String> = Vec::new();
    let mut built = Vec::new();
    for path in &files {
        let (Some(name), Some(kind)) =
            (path.file_stem().and_then(|s| s.to_str()), path.extension().and_then(|e| e.to_str()))
        else {
            continue;
        };
        if !matches!(kind, "hlsl" | "views" | "interface" | "cbvs" | "srvs" | "tsrvs" | "tuavs") {
            continue;
        }
        let Some(profile) = profile(name) else {
            failed.push(format!("{}: not named <16 hex digits>.<compute|pixel|vertex|mesh>.{kind}", path.display()));
            continue;
        };
        let from = modified(path);
        let extension = if kind == "hlsl" { "dxil" } else { kind };
        let to = out.join(format!("{name}.{extension}"));
        built.push(to.clone());
        if kind != "hlsl" {
            if modified(&to) < from
                && let Err(e) = std::fs::copy(path, &to)
            {
                failed.push(format!("{}: {e}", to.display()));
            }
            continue;
        }
        let fresh = |to: &Path| modified(to).is_some_and(|made| Some(made) >= from && Some(made) >= include);
        if !fresh(&to) {
            jobs.push((path.clone(), to, profile, "-O3"));
        }
        if name == "191ecaed66eea3b1.compute" {
            let dir = out.join("nvidia-od");
            std::fs::create_dir_all(&dir).unwrap_or_else(|e| panic!("{}: {e}", dir.display()));
            println!("cargo:rerun-if-changed={}", dir.display());
            let od = dir.join(format!("{name}.dxil"));
            if !fresh(&od) {
                jobs.push((path.clone(), od, profile, "-Od"));
            }
        }
    }
    let gtx_built = gtx_replacements(&sources, &out, include, &mut jobs, &mut failed);
    compile_pending(jobs, &sources, &mut failed);
    assert!(failed.is_empty(), "replacement shaders:\n{}", failed.join("\n"));
    stage_replacements(&out, &built, &gtx_built);
}

fn write_if_changed(path: &Path, content: &str) -> Result<(), String> {
    if std::fs::read_to_string(path).is_ok_and(|cur| cur == content) {
        return Ok(());
    }
    std::fs::write(path, content).map_err(|e| format!("{}: {e}", path.display()))
}

fn copy_sidecar_if_stale(src: &Path, dst: &Path, built: &mut Vec<PathBuf>, failed: &mut Vec<String>) {
    built.push(dst.to_path_buf());
    let same = std::fs::read(src).ok().zip(std::fs::read(dst).ok()).is_some_and(|(a, b)| a == b);
    if !same {
        if let Err(e) = std::fs::copy(src, dst) {
            failed.push(format!("{}: {e}", dst.display()));
        }
    }
}

fn gtx_replacements(
    sources: &Path,
    out: &Path,
    include: Option<SystemTime>,
    jobs: &mut Vec<(PathBuf, PathBuf, &'static str, &'static str)>,
    failed: &mut Vec<String>,
) -> Vec<PathBuf> {
    const GTX_LOCAL_SHADOWS: [&str; 5] = [
        "002e93a6cc2aa355",
        "07c93bfb77fecebb",
        "0e64f14fae060d04",
        "96ccb14ef981fd85",
        "dbdbf36298727135",
    ];
    const GTX_RAYTRACE_VBUFFER: [&str; 6] = [
        "0fa0a1fcb90a8d21",
        "41d9434155880e8a",
        "6d7fe7745ab9c6d8",
        "8e5d070d8d4793ea",
        "08e50a381bf0a55d",
        "381ef16494cc782d",
    ];
    let gtx_out = out.join("gtx");
    let gtx_src = out.join(".gtx-src");
    std::fs::create_dir_all(&gtx_out).unwrap_or_else(|e| panic!("{}: {e}", gtx_out.display()));
    std::fs::create_dir_all(&gtx_src).unwrap_or_else(|e| panic!("{}: {e}", gtx_src.display()));
    println!("cargo:rerun-if-changed={}", gtx_out.display());

    let mut gtx_built = Vec::new();
    let mut handled_sidecars = std::collections::HashSet::new();

    let gtx_sources = sources.join("gtx");
    if let Ok(entries) = std::fs::read_dir(&gtx_sources) {
        let mut gtx_paths: Vec<PathBuf> = entries.flatten().map(|e| e.path()).collect();
        gtx_paths.sort();
        for path in gtx_paths {
            let (Some(name), Some(kind)) =
                (path.file_stem().and_then(|s| s.to_str()), path.extension().and_then(|e| e.to_str()))
            else {
                continue;
            };
            if !matches!(kind, "hlsl" | "interface" | "cbvs" | "srvs" | "tsrvs" | "tuavs") {
                continue;
            }
            let Some(profile) = profile(name) else {
                failed.push(format!("{}: not named <16 hex digits>.<compute|pixel|vertex|mesh>.{kind}", path.display()));
                continue;
            };
            let from = modified(&path);
            let extension = if kind == "hlsl" { "dxil" } else { kind };
            let to = gtx_out.join(format!("{name}.{extension}"));
            if kind != "hlsl" {
                handled_sidecars.insert(to.clone());
                copy_sidecar_if_stale(&path, &to, &mut gtx_built, failed);
                continue;
            }
            gtx_built.push(to.clone());
            let fresh = modified(&to).is_some_and(|made| Some(made) >= from && Some(made) >= include);
            if !fresh {
                jobs.push((path.clone(), to, profile, "-O3"));
            }
            for sc_ext in ["interface", "cbvs", "srvs", "tsrvs", "tuavs"] {
                let gtx_sc = gtx_sources.join(format!("{name}.{sc_ext}"));
                let src_sc = if gtx_sc.is_file() { gtx_sc } else { sources.join(format!("{name}.{sc_ext}")) };
                if src_sc.is_file() {
                    let dst_sc = gtx_out.join(format!("{name}.{sc_ext}"));
                    if handled_sidecars.insert(dst_sc.clone()) {
                        copy_sidecar_if_stale(&src_sc, &dst_sc, &mut gtx_built, failed);
                    }
                }
            }
        }
    }

    for hash in GTX_LOCAL_SHADOWS {
        let orig = sources.join(format!("{hash}.compute.hlsl"));
        if !orig.is_file() {
            continue;
        }
        let Ok(raw) = std::fs::read_to_string(&orig) else {
            failed.push(format!("failed to read {}", orig.display()));
            continue;
        };
        let transformed = format!(
            "#define LARP_GTX_NO_RT_TRACE 1\n{}",
            raw.replace(
                "RaytracingAccelerationStructure scene0 : register(t248, space1); // structure view 0 (.views): the pass's fixed view",
                "static const uint scene0 = 0u;",
            )
            .replace("RaytracingAccelerationStructure _rsS = ResourceDescriptorHeap[_rsH];", "uint _rsS = 0u;")
            .replace("RaytracingAccelerationStructure _rs1S = ResourceDescriptorHeap[_rs1];", "uint _rs1S = 0u;")
            .replace("RaytracingAccelerationStructure _rs3S = ResourceDescriptorHeap[_rs3];", "uint _rs3S = 0u;")
        );
        if transformed.contains("RaytracingAccelerationStructure") || transformed.contains("TraceRayInline") {
            failed.push(format!("{}: unreplaced DXR token in GTX shadow variant", orig.display()));
            continue;
        }
        let gen_hlsl = gtx_src.join(format!("{hash}.compute.hlsl"));
        if let Err(e) = write_if_changed(&gen_hlsl, &transformed) {
            failed.push(e);
            continue;
        }
        let to = gtx_out.join(format!("{hash}.compute.dxil"));
        gtx_built.push(to.clone());
        let from = modified(&orig).max(modified(&gen_hlsl));
        let fresh = modified(&to).is_some_and(|made| Some(made) >= from && Some(made) >= include);
        if !fresh {
            jobs.push((gen_hlsl, to, "cs_6_6", "-O3"));
        }
        let iface = sources.join(format!("{hash}.compute.interface"));
        if iface.is_file() {
            let dst_iface = gtx_out.join(format!("{hash}.compute.interface"));
            if handled_sidecars.insert(dst_iface.clone()) {
                copy_sidecar_if_stale(&iface, &dst_iface, &mut gtx_built, failed);
            }
        }
    }

    for hash in GTX_RAYTRACE_VBUFFER {
        let orig = sources.join(format!("{hash}.compute.hlsl"));
        if !orig.is_file() {
            continue;
        }
        let noop = "// GTX non-DXR no-op: preserves cleared V-buffer (65535u) and skips sky-reflection RT binning.\n[WaveSize(32)]\n[numthreads(32, 1, 1)]\nvoid main() {}\n";
        let gen_hlsl = gtx_src.join(format!("{hash}.compute.hlsl"));
        if let Err(e) = write_if_changed(&gen_hlsl, noop) {
            failed.push(e);
            continue;
        }
        let to = gtx_out.join(format!("{hash}.compute.dxil"));
        gtx_built.push(to.clone());
        let from = modified(&gen_hlsl);
        let fresh = modified(&to).is_some_and(|made| Some(made) >= from);
        if !fresh {
            jobs.push((gen_hlsl, to, "cs_6_6", "-O3"));
        }
    }

    gtx_built
}
