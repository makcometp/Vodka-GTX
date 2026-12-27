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
fn compile(dxc: &Path, from: &Path, to: &Path, profile: &str, opt: &str) -> Result<(), String> {
    let part = to.with_extension("dxil.part");
    let run = Command::new(dxc)
        .args(["-nologo", "-T", profile, "-E", "main", "-HV", "2021", opt, "-Qstrip_reflect"])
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

/// Path suitable for a dxc `#include "..."` on Windows and Unix.
/// Strips the Windows `\\?\` extended prefix that `canonicalize` adds; dxc rejects it.
fn dxc_include_path(path: &Path) -> String {
    let mut s = path
        .canonicalize()
        .unwrap_or_else(|_| path.to_path_buf())
        .to_string_lossy()
        .into_owned();
    if let Some(rest) = s.strip_prefix(r"\\?\") {
        s = rest.to_owned();
    } else if let Some(rest) = s.strip_prefix("//?/") {
        s = rest.to_owned();
    }
    s.replace('\\', "/")
}

/// Compile a software-RayQuery variant (`LARP_SW_RT=1` + `#include sw_rayquery.hlsli`).
fn compile_sw(dxc: &Path, from: &Path, to: &Path, profile: &str, include_hlsli: &Path) -> Result<(), String> {
    let part = to.with_extension("dxil.part");
    let wrapper = to.with_extension("sw-rt.hlsl");
    let inc_s = dxc_include_path(include_hlsli);
    let src_s = dxc_include_path(from);
    let body = format!("#define LARP_SW_RT 1\n#include \"{inc_s}\"\n#include \"{src_s}\"\n");
    std::fs::write(&wrapper, body.as_bytes())
        .map_err(|e| format!("{}: {e}", wrapper.display()))?;
    let run = Command::new(dxc)
        .args(["-nologo", "-T", profile, "-E", "main", "-HV", "2021", "-O3", "-Qstrip_reflect"])
        .arg(&wrapper)
        .arg("-Fo")
        .arg(&part)
        .output()
        .map_err(|e| format!("dxc ({}) did not start: {e}; name the compiler in DXC", dxc.display()))?;
    let _ = std::fs::remove_file(&wrapper);
    if !run.status.success() {
        return Err(format!("{} (sw-rt):\n{}", from.display(), String::from_utf8_lossy(&run.stderr)));
    }
    std::fs::rename(&part, to).map_err(|e| format!("{}: {e}", to.display()))
}

/// Compile a GTX-miss reflection/probe sidecar variant (`LARP_GTX_MISS=1`)
/// into `target/shader-replace/gtx-miss/`.
fn compile_gtx_miss(dxc: &Path, from: &Path, to: &Path, profile: &str) -> Result<(), String> {
    let part = to.with_extension("dxil.part");
    let wrapper = to.with_extension("gtx-miss.hlsl");
    let inc_dir = from.parent().map(dxc_include_path).unwrap_or_else(|| ".".to_owned());
    let src_s = dxc_include_path(from);
    let body = format!("#define LARP_GTX_MISS 1\n#include \"{src_s}\"\n");
    std::fs::write(&wrapper, body.as_bytes())
        .map_err(|e| format!("{}: {e}", wrapper.display()))?;
    let run = Command::new(dxc)
        .args(["-nologo", "-T", profile, "-E", "main", "-HV", "2021", "-O3", "-Qstrip_reflect"])
        .arg("-I")
        .arg(&inc_dir)
        .arg(&wrapper)
        .arg("-Fo")
        .arg(&part)
        .output()
        .map_err(|e| format!("dxc ({}) did not start: {e}; name the compiler in DXC", dxc.display()))?;
    let _ = std::fs::remove_file(&wrapper);
    if !run.status.success() {
        return Err(format!("{} (gtx-miss):\n{}", from.display(), String::from_utf8_lossy(&run.stderr)));
    }
    std::fs::rename(&part, to).map_err(|e| format!("{}: {e}", to.display()))
}

/// Compile a GTX-turbo probe fast-path sidecar variant (`LARP_GTX_MISS=1`, `LARP_GTX_TURBO=1`)
/// into `target/shader-replace/gtx-turbo/`.
fn compile_gtx_turbo(dxc: &Path, from: &Path, to: &Path, profile: &str) -> Result<(), String> {
    let part = to.with_extension("dxil.part");
    let wrapper = to.with_extension("gtx-turbo.hlsl");
    let inc_dir = from.parent().map(dxc_include_path).unwrap_or_else(|| ".".to_owned());
    let src_s = dxc_include_path(from);
    let body = format!("#define LARP_GTX_MISS 1\n#define LARP_GTX_TURBO 1\n#include \"{src_s}\"\n");
    std::fs::write(&wrapper, body.as_bytes())
        .map_err(|e| format!("{}: {e}", wrapper.display()))?;
    let run = Command::new(dxc)
        .args(["-nologo", "-T", profile, "-E", "main", "-HV", "2021", "-O3", "-Qstrip_reflect"])
        .arg("-I")
        .arg(&inc_dir)
        .arg(&wrapper)
        .arg("-Fo")
        .arg(&part)
        .output()
        .map_err(|e| format!("dxc ({}) did not start: {e}; name the compiler in DXC", dxc.display()))?;
    let _ = std::fs::remove_file(&wrapper);
    if !run.status.success() {
        return Err(format!("{} (gtx-turbo):\n{}", from.display(), String::from_utf8_lossy(&run.stderr)));
    }
    std::fs::rename(&part, to).map_err(|e| format!("{}: {e}", to.display()))
}

/// The loader checks beside the executable and two directories above it.
/// Only the usual `target/<triple>/<profile>` layout reaches the packager's
/// shader folder that way. Stage the same files beside other Cargo builds.
fn stage_replacements(out: &Path, built: &[PathBuf]) {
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
        // Stage software-RayQuery and GTX sidecar variants for non-tier-1.1 hosts.
        for sub in ["sw-rt", "gtx-miss", "gtx-turbo"] {
            let sub_dir = out.join(sub);
            if sub_dir.is_dir() {
                let sub_files: Vec<PathBuf> = std::fs::read_dir(&sub_dir)
                    .into_iter()
                    .flatten()
                    .flatten()
                    .map(|e| e.path())
                    .filter(|p| p.is_file())
                    .collect();
                if !sub_files.is_empty() {
                    stage(&dir.join(sub), &sub_files);
                }
            }
        }
    }
}

// The output directory is locked across builds. Within a build every job
// owns a distinct destination (and staging file). Limit parallel DXC memory
// use even on large machines, and keep cargo -j1 serial.
fn compile_pending(jobs: Vec<(&Path, PathBuf, &str, &str)>, failed: &mut Vec<String>) {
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
            .filter_map(|(from, to, profile, opt)| compile(&compiler, from, &to, profile, opt).err())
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
            jobs.push((path.as_path(), to, profile, "-O3"));
        }
        if name == "191ecaed66eea3b1.compute" {
            let dir = out.join("nvidia-od");
            std::fs::create_dir_all(&dir).unwrap_or_else(|e| panic!("{}: {e}", dir.display()));
            println!("cargo:rerun-if-changed={}", dir.display());
            let od = dir.join(format!("{name}.dxil"));
            if !fresh(&od) {
                jobs.push((path.as_path(), od, profile, "-Od"));
            }
        }
    }
    compile_pending(jobs, &mut failed);
    // Dedicated SW-RT compiles (need LARP_SW_RT=1 + #include sw_rayquery.hlsli).
    let sw_include = sources.join("sw_rayquery.hlsli");
    if sw_include.is_file() {
        let mut sw_jobs: Vec<(&Path, PathBuf, &str)> = Vec::new();
        for path in &files {
            let (Some(name), Some(kind)) =
                (path.file_stem().and_then(|s| s.to_str()), path.extension().and_then(|e| e.to_str()))
            else { continue; };
            if kind != "hlsl" { continue; }
            let Some(profile) = profile(name) else { continue; };
            if !path.with_extension("views").is_file() { continue; }
            let dir = out.join("sw-rt");
            std::fs::create_dir_all(&dir).unwrap_or_else(|e| panic!("{}: {e}", dir.display()));
            let from_mod = modified(path);
            let sw = dir.join(format!("{name}.dxil"));
            if !modified(&sw).is_some_and(|made| Some(made) >= from_mod && Some(made) >= include) {
                sw_jobs.push((path.as_path(), sw, profile));
            }
            for ext in ["views", "interface", "cbvs", "srvs", "tsrvs", "tuavs"] {
                let src = path.with_extension(ext);
                if src.is_file() {
                    let dst = dir.join(format!("{name}.{ext}"));
                    if modified(&dst) < modified(&src) {
                        let _ = std::fs::copy(&src, &dst);
                    }
                }
            }
        }
        if !sw_jobs.is_empty() {
            let compiler = dxc();
            for (from, to, profile) in sw_jobs {
                if let Err(e) = compile_sw(&compiler, from, &to, profile, &sw_include) {
                    failed.push(e);
                }
            }
        }
    }
    // Dedicated GTX-miss reflection/probe sidecars (disable broken RT-only tile flags
    // on smooth glass/cars and apply pre-filtered mip floor to 8x8 octahedral probes).
    // v4.5: Added 191ecaed (flicker-free soft 9-tap PCF/PCSS + smooth contact shadows),
    // 34fb51b8 (NaN/firefly-safe temporal GI + safe tonemap_inv), and 7c649c42
    // (flicker-free bloom + soft firefly rolloff for indoor neon/eyes/highlights).
    const GTX_MISS_STEMS: &[&str] = &[
        "f0c91b4d2578f5bf.compute",
        "2dc364df5d3278b8.compute",
        "940c2635dc1312f4.compute",
        "191ecaed66eea3b1.compute",
        "34fb51b8a0312e82.compute",
        "7c649c422f6208e4.pixel",
    ];
    let mut gtx_jobs: Vec<(&Path, PathBuf, &str)> = Vec::new();
    let gtx_dir = out.join("gtx-miss");
    for path in &files {
        let (Some(name), Some(kind)) =
            (path.file_stem().and_then(|s| s.to_str()), path.extension().and_then(|e| e.to_str()))
        else { continue; };
        if kind != "hlsl" || !GTX_MISS_STEMS.contains(&name) { continue; }
        let Some(profile) = profile(name) else { continue; };
        std::fs::create_dir_all(&gtx_dir).unwrap_or_else(|e| panic!("{}: {e}", gtx_dir.display()));
        let from_mod = modified(path);
        let dst = gtx_dir.join(format!("{name}.dxil"));
        if !modified(&dst).is_some_and(|made| Some(made) >= from_mod && Some(made) >= include) {
            gtx_jobs.push((path.as_path(), dst, profile));
        }
        for ext in ["views", "interface", "cbvs", "srvs", "tsrvs", "tuavs"] {
            let src = path.with_extension(ext);
            if src.is_file() {
                let sidecar = gtx_dir.join(format!("{name}.{ext}"));
                if modified(&sidecar) < modified(&src) {
                    let _ = std::fs::copy(&src, &sidecar);
                }
            }
        }
    }
    if !gtx_jobs.is_empty() {
        let compiler = dxc();
        for (from, to, profile) in gtx_jobs {
            if let Err(e) = compile_gtx_miss(&compiler, from, &to, profile) {
                failed.push(e);
            }
        }
    }
    // Restored from 12064fe: compile 5 heavy CS_TraceShadowRays_* local-light shadow passes
    // into gtx-miss/ with LARP_GTX_NO_RT_TRACE=1 (valid miss UAV output, zero BVH/RayQuery work)
    // and 6 RaytraceVBuffer binning passes as clean no-op compute shaders.
    const GTX_LOCAL_SHADOWS: &[&str] = &[
        "002e93a6cc2aa355",
        "07c93bfb77fecebb",
        "0e64f14fae060d04",
        "96ccb14ef981fd85",
        "dbdbf36298727135",
    ];
    // v4.4: Removed GTX_RAYTRACE_VBUFFER empty `void main() {}` no-ops. All 6 shaders
    // contain InterlockedAdd atomics and write packed UAV textures/buffers; leaving them
    // uninitialized caused stale VRAM rainbow/magenta/cyan/green blotches on shadows.
    // Delete any stale v4.3 no-op binaries from gtx_dir so incremental rebuilds stay clean.
    const REMOVED_GTX_VBUFFER_NOOPS: &[&str] = &[
        "0fa0a1fcb90a8d21",
        "41d9434155880e8a",
        "6d7fe7745ab9c6d8",
        "8e5d070d8d4793ea",
        "08e50a381bf0a55d",
        "381ef16494cc782d",
    ];
    for hash in REMOVED_GTX_VBUFFER_NOOPS {
        let _ = std::fs::remove_file(gtx_dir.join(format!("{hash}.compute.dxil")));
    }
    let gtx_src = out.join(".gtx-src");
    let mut gtx_raw_jobs: Vec<(PathBuf, PathBuf, &str)> = Vec::new();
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
        if transformed.contains("RaytracingAccelerationStructure") || transformed.contains("TraceRayInline") || transformed.contains("RayQuery") {
            failed.push(format!("{}: unreplaced DXR token in GTX local-shadow variant", orig.display()));
            continue;
        }
        std::fs::create_dir_all(&gtx_dir).unwrap_or_else(|e| panic!("{}: {e}", gtx_dir.display()));
        std::fs::create_dir_all(&gtx_src).unwrap_or_else(|e| panic!("{}: {e}", gtx_src.display()));
        let gen_hlsl = gtx_src.join(format!("{hash}.compute.hlsl"));
        let cur_same = std::fs::read_to_string(&gen_hlsl).is_ok_and(|cur| cur == transformed);
        if !cur_same {
            if let Err(e) = std::fs::write(&gen_hlsl, transformed.as_bytes()) {
                failed.push(format!("{}: {e}", gen_hlsl.display()));
                continue;
            }
        }
        let dst = gtx_dir.join(format!("{hash}.compute.dxil"));
        let from_mod = modified(&orig).max(modified(&gen_hlsl));
        if !modified(&dst).is_some_and(|made| Some(made) >= from_mod && Some(made) >= include) {
            gtx_raw_jobs.push((gen_hlsl, dst, "cs_6_6"));
        }
    }
    // (GTX_RAYTRACE_VBUFFER no-op generation removed in v4.4 — see REMOVED_GTX_VBUFFER_NOOPS above.)
    if !gtx_raw_jobs.is_empty() {
        let compiler = dxc();
        let inc_dir = dxc_include_path(&sources);
        for (from, to, profile) in gtx_raw_jobs {
            let part = to.with_extension("dxil.part");
            let run = Command::new(&compiler)
                .args(["-nologo", "-T", profile, "-E", "main", "-HV", "2021", "-O3", "-Qstrip_reflect"])
                .arg("-I")
                .arg(&inc_dir)
                .arg(&from)
                .arg("-Fo")
                .arg(&part)
                .output();
            match run {
                Ok(out) if out.status.success() => {
                    if let Err(e) = std::fs::rename(&part, &to) {
                        failed.push(format!("{}: {e}", to.display()));
                    }
                }
                Ok(out) => failed.push(format!("{}:
{}", from.display(), String::from_utf8_lossy(&out.stderr))),
                Err(e) => failed.push(format!("dxc ({}) did not start: {e}", compiler.display())),
            }
        }
    }
    // Safe stripe-free GTX-turbo sidecars (default-on in LARP_RT=gtx-miss; LARP_GTX_TURBO=0 disables).
    // 2dc364df/940c2635/34fb51b8 stay on full-grid gtx-miss/ to prevent vertical GI striping & hair blocks.
    // 191ecaed66eea3b1 (shadows) stays on full 12-tap PCSS + 12-step contact shadows
    // to prevent binary black shadow edges and missing contact shadows under cars/feet.
    const GTX_TURBO_STEMS: &[&str] = &[
        "0908c3a85098c08c.compute",
        "456f02b52910aabc.pixel",
        "7c1419b5888b6d38.compute",
    ];
    let mut turbo_jobs: Vec<(&Path, PathBuf, &str)> = Vec::new();
    let turbo_dir = out.join("gtx-turbo");
    for path in &files {
        let (Some(name), Some(kind)) =
            (path.file_stem().and_then(|s| s.to_str()), path.extension().and_then(|e| e.to_str()))
        else { continue; };
        if kind != "hlsl" || !GTX_TURBO_STEMS.contains(&name) { continue; }
        let Some(profile) = profile(name) else { continue; };
        std::fs::create_dir_all(&turbo_dir).unwrap_or_else(|e| panic!("{}: {e}", turbo_dir.display()));
        let from_mod = modified(path);
        let dst = turbo_dir.join(format!("{name}.dxil"));
        if !modified(&dst).is_some_and(|made| Some(made) >= from_mod && Some(made) >= include) {
            turbo_jobs.push((path.as_path(), dst, profile));
        }
        for ext in ["views", "interface", "cbvs", "srvs", "tsrvs", "tuavs"] {
            let src = path.with_extension(ext);
            if src.is_file() {
                let sidecar = turbo_dir.join(format!("{name}.{ext}"));
                if modified(&sidecar) < modified(&src) {
                    let _ = std::fs::copy(&src, &sidecar);
                }
            }
        }
    }
    if !turbo_jobs.is_empty() {
        let compiler = dxc();
        for (from, to, profile) in turbo_jobs {
            if let Err(e) = compile_gtx_turbo(&compiler, from, &to, profile) {
                failed.push(e);
            }
        }
    }
    assert!(failed.is_empty(), "replacement shaders:\n{}", failed.join("\n"));
    stage_replacements(&out, &built);
}
