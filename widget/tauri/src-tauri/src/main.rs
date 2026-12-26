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
use tauri::{AppHandle, Emitter, Manager, State, WebviewUrl, WebviewWindow, WebviewWindowBuilder, WindowEvent};

const STYLES: &str = include_str!("../../../themes.json");
const PROVIDERS: &str = include_str!("../../../providers.json");
const SIGN_IN: &str = include_str!("../../../provider-sign-in.json");

struct Widget {
    root: PathBuf,
    preferences: PathBuf,
    saving: Mutex<()>,
}

#[tauri::command]
async fn read_usage(state: State<'_, Widget>, fresh: Option<bool>) -> Result<Value, String> {
    let root = state.root.clone();
    tauri::async_runtime::spawn_blocking(move || fetch(root, fresh.unwrap_or(false)))
        .await
        .map_err(|_| "Quota reader stopped".to_owned())?
}

#[tauri::command]
async fn read_tokens(state: State<'_, Widget>, provider: String, period: String) -> Result<Value, String> {
    if !["codex", "claude", "agy", "copilot", "kimi"].contains(&provider.as_str())
        || !["today", "week", "month", "all"].contains(&period.as_str())
    {
        return Err("Unknown token report".into());
    }
    let root = state.root.clone();
    tauri::async_runtime::spawn_blocking(move || run_reader(root, "tokens.ps1", &["-Provider", &provider, "-Period", &period], READ_LIMIT))
        .await
        .map_err(|_| "Token reader stopped".to_owned())?
}

// Whether the providers' status pages report an incident: plain public reads, nothing about the user is sent.
#[tauri::command]
async fn read_status(state: State<'_, Widget>) -> Result<Value, String> {
    let root = state.root.clone();
    tauri::async_runtime::spawn_blocking(move || run_reader(root, "status.ps1", &[], READ_LIMIT))
        .await
        .map_err(|_| "Status reader stopped".to_owned())?
}

// The last 30 days of quota readings that read.ps1 keeps beside the preferences, one line per change.
#[tauri::command]
fn read_history(state: State<'_, Widget>) -> Value {
    let path = state.preferences.with_file_name("history.jsonl");
    let Ok(file) = fs::File::open(path) else { return json!([]) };
    let mut text = String::new();
    // The file is pruned to stay near 1.5 MB, so this cap is only a safety net.
    let _ = file.take(2 * 1024 * 1024).read_to_string(&mut text);
    let since = std::time::SystemTime::now().duration_since(std::time::UNIX_EPOCH).map_or(0, |time| time.as_secs()).saturating_sub(30 * 86400);
    Value::Array(text.lines()
        .filter_map(|line| serde_json::from_str::<Value>(line).ok())
        .filter(|entry| entry["t"].as_u64().is_some_and(|time| time >= since) && entry["p"].is_string() && entry["w"].is_object())
        .collect())
}

#[tauri::command]
async fn check_update(state: State<'_, Widget>) -> Result<Value, String> {
    let root = state.root.clone();
    tauri::async_runtime::spawn_blocking(move || run_reader(root, "update.ps1", &[], UPDATE_LIMIT))
        .await
        .map_err(|_| "Update check stopped".to_owned())?
}

fn fetch(root: PathBuf, fresh: bool) -> Result<Value, String> {
    run_reader(root, "read.ps1", &["-MaxAgeSeconds", if fresh { "0" } else { "20" }], READ_LIMIT)
}

// The providers are read at the same time. One that does not answer is given up on after 40 seconds, Claude after two calls.
const READ_LIMIT: Duration = Duration::from_secs(150);
// The update check downloads the whole installer, about 50 MB, so a slow connection needs longer.
const UPDATE_LIMIT: Duration = Duration::from_secs(30 * 60);

fn run_reader(root: PathBuf, script: &str, arguments: &[&str], limit: Duration) -> Result<Value, String> {
    let shell = PathBuf::from(std::env::var_os("SystemRoot").ok_or("Windows path unavailable")?)
        .join("System32/WindowsPowerShell/v1.0/powershell.exe");
    let script = root.join(script);
    let mut child = Command::new(shell)
        .args(["-NoProfile", "-NonInteractive", "-ExecutionPolicy", "Bypass", "-File"])
        .arg(script)
        .args(arguments)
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
        if started.elapsed() >= limit {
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
    let catalog: Value = serde_json::from_str(PROVIDERS).map_err(|_| "Invalid provider catalog")?;
    let safe = json!({
        "interface": prefs.get("interface"),
        "x": prefs.get("x").and_then(Value::as_f64),
        "y": prefs.get("y").and_then(Value::as_f64),
        "topmost": prefs.get("topmost").and_then(Value::as_bool).unwrap_or(false),
        "style": prefs.get("style").and_then(Value::as_str).filter(|s| s.len() <= 32),
        "providers": prefs.get("providers").and_then(Value::as_array).map(|p| p.iter().filter_map(Value::as_str).filter(|n| catalog.get(*n).is_some()).collect::<Vec<_>>())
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

#[tauri::command]
async fn sign_in_provider(state: State<'_, Widget>, provider: String) -> Result<&'static str, String> {
    let catalog: Value = serde_json::from_str(SIGN_IN).map_err(|_| "Invalid sign-in catalog")?;
    if catalog.get(&provider).is_none() {
        return Err("Unknown provider".into());
    }
    let root = state.root.clone();
    tauri::async_runtime::spawn_blocking(move || {
        let shell = PathBuf::from(std::env::var_os("SystemRoot").ok_or("Windows path unavailable")?)
            .join("System32/WindowsPowerShell/v1.0/powershell.exe");
        let status = Command::new(shell)
            .args(["-NoProfile", "-NonInteractive", "-ExecutionPolicy", "Bypass", "-File"])
            .arg(root.join("Open-ProviderSignIn.ps1"))
            .args(["-Provider", &provider])
            .creation_flags(0x0800_0000)
            .status()
            .map_err(|_| "Could not open provider sign-in")?;
        match status.code() {
            Some(0) => Ok("signed-in"),
            Some(2) => Ok("browser"),
            Some(3) => Ok("client"),
            _ => Err("Provider sign-in did not finish".into()),
        }
    })
    .await
    .map_err(|_| "Provider sign-in stopped".to_owned())?
}

#[tauri::command]
async fn open_styles(app: AppHandle) -> Result<(), String> {
    if let Some(window) = app.get_webview_window("styles") {
        window.unminimize().map_err(|error| error.to_string())?;
        return window.set_focus().map_err(|error| error.to_string());
    }
    let (width, height) = app.primary_monitor().ok().flatten().map_or((600.0, 690.0), |monitor| {
        let area = monitor.work_area().size.to_logical::<f64>(monitor.scale_factor());
        ((area.width - 24.0).clamp(360.0, 600.0), (area.height - 54.0).clamp(340.0, 690.0))
    });
    let window = WebviewWindowBuilder::new(&app, "styles", WebviewUrl::App("index.html?view=styles".into()))
        .title("Quota Desk Styles")
        .skip_taskbar(true)
        .inner_size(width, height)
        .min_inner_size(360.0, 340.0)
        .decorations(false)
        .transparent(true)
        .shadow(false)
        .center()
        .drag_and_drop(false)
        .build()
        .map_err(|error| error.to_string())?;
    window.on_window_event(move |event| {
        if matches!(event, WindowEvent::Destroyed) {
            if let Some(main) = app.get_webview_window("main") {
                let _ = main.set_focus();
                let _ = app.emit_to("main", "quota-style", json!({ "name": null, "commit": false, "restoreFocus": true }));
            }
        }
    });
    Ok(())
}

#[tauri::command]
async fn open_details(app: AppHandle, provider: String) -> Result<(), String> {
    let catalog: Value = serde_json::from_str(PROVIDERS).map_err(|_| "Invalid provider catalog")?;
    if !catalog.as_object().is_some_and(|names| names.values().any(|id| id.as_str() == Some(&provider))) {
        return Err("Unknown provider".into());
    }
    if let Some(window) = app.get_webview_window("details") {
        window.show().map_err(|error| error.to_string())?;
        window.unminimize().map_err(|error| error.to_string())?;
        window.set_focus().map_err(|error| error.to_string())?;
        return app.emit_to("details", "quota-show", provider).map_err(|error| error.to_string());
    }
    let (width, height) = app.primary_monitor().ok().flatten().map_or((720.0, 820.0), |monitor| {
        let area = monitor.work_area().size.to_logical::<f64>(monitor.scale_factor());
        ((area.width - 24.0).clamp(360.0, 720.0), (area.height - 48.0).clamp(340.0, 860.0))
    });
    let pinned = app.get_webview_window("main").is_some_and(|main| main.is_always_on_top().unwrap_or(false));
    let url = format!("index.html?view=details&provider={provider}");
    WebviewWindowBuilder::new(&app, "details", WebviewUrl::App(url.into()))
        .title("Quota Desk Details")
        .inner_size(width, height)
        .decorations(false)
        .transparent(true)
        .shadow(false)
        .resizable(true)
        .min_inner_size(360.0, 340.0)
        .maximizable(false)
        .always_on_top(pinned)
        .skip_taskbar(true)
        .center()
        .drag_and_drop(false)
        .build()
        .map_err(|error| error.to_string())?;
    Ok(())
}

#[tauri::command]
fn change_style(window: WebviewWindow, name: Option<String>, commit: bool) -> Result<(), String> {
    if window.label() != "styles" {
        return Err("Open the Style chooser to change themes".into());
    }
    if let Some(ref name) = name {
        let themes: Vec<Value> = serde_json::from_str(STYLES).map_err(|_| "Invalid theme catalog")?;
        if !themes.iter().any(|theme| theme["name"].as_str() == Some(name)) {
            return Err("Unknown theme".into());
        }
    }
    window.emit_to("main", "quota-style", json!({ "name": name, "commit": commit }))
        .map_err(|error| error.to_string())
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
                let _ = note.unminimize();
                let _ = note.set_focus();
            }
        }))
        .on_window_event(|window, event| {
            if window.label() == "main" && matches!(event, WindowEvent::Destroyed) {
                for label in ["styles", "details"] {
                    if let Some(other) = window.get_webview_window(label) {
                        let _ = other.close();
                    }
                }
            }
        })
        .manage(Widget { root, preferences, saving: Mutex::new(()) })
        .invoke_handler(tauri::generate_handler![read_usage, load_preferences, save_preferences, open_settings, open_styles, change_style, sign_in_provider, open_details, read_tokens, check_update, read_status, read_history])
        .run(tauri::generate_context!())
        .expect("Could not run Quota Desk");
}
