#![cfg_attr(not(debug_assertions), windows_subsystem = "windows")]

use serde_json::{json, Value};
use std::{
    fs,
    io::Read,
    os::windows::process::CommandExt,
    path::PathBuf,
    process::{Command, Stdio},
    sync::Mutex,
    thread,
    time::{Duration, Instant},
};
use tauri::{Manager, State};

struct Widget {
    root: PathBuf,
    preferences: PathBuf,
    saving: Mutex<()>,
}

#[tauri::command]
async fn read_usage(state: State<'_, Widget>) -> Result<Value, String> {
    let root = state.root.clone();
    tauri::async_runtime::spawn_blocking(move || fetch(root))
        .await
        .map_err(|_| "Quota reader stopped".to_owned())?
}

fn fetch(root: PathBuf) -> Result<Value, String> {
    let shell = PathBuf::from(std::env::var_os("SystemRoot").ok_or("Windows path unavailable")?)
        .join("System32/WindowsPowerShell/v1.0/powershell.exe");
    let script = root.join("read.ps1");
    let mut child = Command::new(shell)
        .args(["-NoProfile", "-NonInteractive", "-ExecutionPolicy", "Bypass", "-File"])
        .arg(script)
        .current_dir(root)
        .creation_flags(0x0800_0000)
        .stdout(Stdio::piped())
        .stderr(Stdio::null())
        .spawn()
        .map_err(|_| "Could not start quota reader")?;
    let out = child.stdout.take().ok_or("Quota output unavailable")?;
    let read = thread::spawn(move || {
        let mut bytes = Vec::new();
        out.take(64 * 1024).read_to_end(&mut bytes).map(|_| bytes)
    });
    let started = Instant::now();
    loop {
        if let Some(status) = child.try_wait().map_err(|_| "Quota reader stopped")? {
            if !status.success() {
                return Err("Quota reader failed".into());
            }
            let bytes = read.join().map_err(|_| "Quota reader stopped")?.map_err(|_| "Could not read quota data")?;
            return serde_json::from_slice(&bytes).map_err(|_| "Invalid quota data".into());
        }
        if started.elapsed() >= Duration::from_secs(60) {
            if let Some(system) = std::env::var_os("SystemRoot") {
                let taskkill = PathBuf::from(system).join("System32/taskkill.exe");
                let _ = Command::new(taskkill)
                    .args(["/PID", &child.id().to_string(), "/T", "/F"])
                    .creation_flags(0x0800_0000)
                    .stdout(Stdio::null()).stderr(Stdio::null()).status();
            }
            let _ = child.kill();
            let _ = child.wait();
            return Err("Quota refresh timed out".into());
        }
        thread::sleep(Duration::from_millis(100));
    }
}

#[tauri::command]
fn load_preferences(state: State<'_, Widget>) -> Value {
    fs::read(&state.preferences).ok()
        .and_then(|contents| serde_json::from_slice(&contents).ok())
        .unwrap_or_else(|| json!({}))
}

#[tauri::command]
fn save_preferences(state: State<'_, Widget>, prefs: Value) -> Result<(), String> {
    let _guard = state.saving.lock().map_err(|_| "Settings busy")?;
    let safe = json!({
        "interface": prefs.get("interface"),
        "x": prefs.get("x").and_then(Value::as_f64),
        "y": prefs.get("y").and_then(Value::as_f64),
        "topmost": prefs.get("topmost").and_then(Value::as_bool).unwrap_or(false),
        "style": prefs.get("style").and_then(Value::as_str).filter(|s| s.len() <= 32),
        "providers": prefs.get("providers").and_then(Value::as_array).map(|p| p.iter().filter_map(Value::as_str).filter(|n| ["Codex / ChatGPT","Claude","Antigravity","GitHub Copilot","Cursor","Grok","Kimi","Z.ai","Alibaba","OpenCode Go","Minimax","DeepSeek","OpenRouter","ElevenLabs","Devin"].contains(n)).collect::<Vec<_>>())
    });
    fs::create_dir_all(state.preferences.parent().ok_or("Settings path missing")?).map_err(|_| "Cannot create settings folder")?;
    let temp = state.preferences.with_extension("tmp");
    fs::write(&temp, safe.to_string()).map_err(|_| "Cannot write settings")?;
    fs::rename(temp, &state.preferences).map_err(|_| "Cannot save settings".into())
}

#[tauri::command]
fn open_settings(state: State<'_, Widget>) -> Result<(), String> {
    let shell = PathBuf::from(std::env::var_os("SystemRoot").ok_or("Windows path unavailable")?).join("System32/WindowsPowerShell/v1.0/powershell.exe");
    Command::new(shell).args(["-NoProfile", "-STA", "-WindowStyle", "Hidden", "-ExecutionPolicy", "Bypass", "-File"])
        .arg(state.root.join("Settings.ps1")).args(["-WidgetProcessId", &std::process::id().to_string(), "-Interface", "tauri"])
        .creation_flags(0x0800_0000).spawn().map_err(|_| "Could not open settings".to_owned())?;
    Ok(())
}
fn main() {
    let root = std::env::args_os().nth(1).map(PathBuf::from)
        .unwrap_or_else(|| PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../.."));
    let preferences = PathBuf::from(std::env::var_os("LOCALAPPDATA").unwrap_or_default())
        .join("OrchestraWidget/position.json");

    tauri::Builder::default()
        .plugin(tauri_plugin_single_instance::init(|app, _, _| {
            if let Some(note) = app.get_webview_window("main") {
                let _ = note.show();
                let _ = note.set_focus();
            }
        }))
        .manage(Widget { root, preferences, saving: Mutex::new(()) })
        .invoke_handler(tauri::generate_handler![read_usage, load_preferences, save_preferences, open_settings])
        .run(tauri::generate_context!())
        .expect("Could not run the quota note");
}
