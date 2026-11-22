import os
import sys
import time
import subprocess
import threading
from concurrent.futures import ThreadPoolExecutor

# Force UTF-8 encoding for stdout/stderr to support emojis
if sys.stdout.encoding != 'utf-8':
    try:
        sys.stdout.reconfigure(encoding='utf-8')
        sys.stderr.reconfigure(encoding='utf-8')
    except AttributeError:
        # Fallback for old python versions if reconfigure is not available
        import io
        sys.stdout = io.TextIOWrapper(sys.stdout.buffer, encoding='utf-8')
        sys.stderr = io.TextIOWrapper(sys.stderr.buffer, encoding='utf-8')

# Paths
LOCALAPPDATA = os.environ.get("LOCALAPPDATA", "")
ADB_PATH = os.path.join(LOCALAPPDATA, "Android", "Sdk", "platform-tools", "adb.exe")
EMULATOR_PATH = os.path.join(LOCALAPPDATA, "Android", "Sdk", "emulator", "emulator.exe")

# Fallbacks if paths do not exist in standard localappdata
if not os.path.exists(ADB_PATH):
    ADB_PATH = "adb.exe"
if not os.path.exists(EMULATOR_PATH):
    EMULATOR_PATH = "emulator.exe"

PACKAGE_NAME = "com.reliefsync.reliefsync_pro"
ACTIVITY_NAME = f"{PACKAGE_NAME}/{PACKAGE_NAME}.MainActivity"
APK_PATH = os.path.join("frontend", "build", "app", "outputs", "flutter-apk", "app-debug.apk")

def run_cmd(cmd, cwd=None):
    """Helper to run command and return output."""
    try:
        result = subprocess.run(cmd, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True, cwd=cwd, shell=True)
        return result.returncode, result.stdout.strip(), result.stderr.strip()
    except Exception as e:
        return -1, "", str(e)

def get_connected_devices():
    """Detects connected devices via adb devices."""
    code, out, err = run_cmd([ADB_PATH, "devices"])
    devices = []
    if code == 0:
        lines = out.splitlines()
        for line in lines[1:]:
            if not line.strip():
                continue
            parts = line.split()
            if len(parts) >= 2 and parts[1] == "device":
                devices.append(parts[0])
    return devices

def get_available_avds():
    """Gets list of available AVDs."""
    code, out, err = run_cmd([EMULATOR_PATH, "-list-avds"])
    if code == 0:
        return [line.strip() for line in out.splitlines() if line.strip()]
    return []

def start_emulator():
    """Launches the first available emulator and waits for it to boot."""
    avds = get_available_avds()
    if not avds:
        print("❌ No Android Virtual Devices (AVD) found to start.")
        return None
    
    avd_name = avds[0]
    print(f"🚀 Starting emulator AVD: {avd_name}...")
    
    # Launch emulator in background
    cmd = f'"{EMULATOR_PATH}" -avd {avd_name} -no-snapshot-load'
    subprocess.Popen(cmd, shell=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    
    # Wait for the emulator to show up in adb
    print("⏳ Waiting for emulator to connect to ADB...")
    emulator_id = None
    for _ in range(60):
        time.sleep(2)
        devices = get_connected_devices()
        for d in devices:
            if "emulator" in d:
                emulator_id = d
                break
        if emulator_id:
            break
            
    if not emulator_id:
        print("❌ Emulator failed to connect to ADB in 2 minutes.")
        return None
        
    print(f"⏳ Emulator connected ({emulator_id}). Waiting for boot to complete...")
    for _ in range(60):
        time.sleep(2)
        code, out, err = run_cmd([ADB_PATH, "-s", emulator_id, "shell", "getprop", "sys.boot_completed"])
        if out == "1":
            print("✅ Emulator booted successfully!")
            return emulator_id
            
    print("⚠️ Emulator boot check timed out, continuing anyway.")
    return emulator_id

def get_device_info(device_id):
    """Retrieves device model and Android version."""
    _, model, _ = run_cmd([ADB_PATH, "-s", device_id, "shell", "getprop", "ro.product.model"])
    _, release, _ = run_cmd([ADB_PATH, "-s", device_id, "shell", "getprop", "ro.build.version.release"])
    return model or "Unknown Device", release or "Unknown OS"

def run_test_on_device(device_id, results):
    """Performs installation, launch, smoke test, performance check, and logs for a device."""
    device_model, os_ver = get_device_info(device_id)
    print(f"📱 [{device_id}] Starting test suite on {device_model} (Android {os_ver})...")
    
    device_result = {
        "device_id": device_id,
        "model": device_model,
        "os_version": os_ver,
        "install_status": "Failed",
        "launch_status": "Failed",
        "smoke_test_status": "Failed",
        "launch_time_ms": 0,
        "memory_usage_mb": 0,
        "crashes_found": [],
        "errors_count": 0
    }
    
    try:
        # 1. Install APK
        print(f"📦 [{device_id}] Installing APK...")
        code, out, err = run_cmd([ADB_PATH, "-s", device_id, "install", "-r", f'"{APK_PATH}"'])
        if code != 0 or "Success" not in out:
            print(f"❌ [{device_id}] Installation failed: {err or out}")
            device_result["install_status"] = f"Failed: {err or out}"
            results[device_id] = device_result
            return
        device_result["install_status"] = "Success"
        
        # 2. Clear logcat & Start Capture
        print(f"🧹 [{device_id}] Clearing logcat and starting background capture...")
        run_cmd([ADB_PATH, "-s", device_id, "logcat", "-c"])
        log_file_path = f"device_{device_id}_logcat.log"
        logcat_proc = subprocess.Popen(
            f'"{ADB_PATH}" -s {device_id} logcat',
            shell=True,
            stdout=open(log_file_path, "w", encoding="utf-8", errors="ignore"),
            stderr=subprocess.DEVNULL
        )
        
        # 3. Launch Application & Measure Performance
        print(f"⚡ [{device_id}] Launching application...")
        # Force stop first
        run_cmd([ADB_PATH, "-s", device_id, "shell", "am", "force-stop", PACKAGE_NAME])
        time.sleep(1)
        
        code, out, err = run_cmd([ADB_PATH, "-s", device_id, "shell", "am", "start-activity", "-W", "-n", ACTIVITY_NAME])
        if code == 0:
            device_result["launch_status"] = "Success"
            # Parse launch time
            for line in out.splitlines():
                if "TotalTime:" in line or "WaitTime:" in line:
                    parts = line.split(":")
                    if len(parts) >= 2:
                        try:
                            device_result["launch_time_ms"] = int(parts[1].strip())
                        except ValueError:
                            pass
        else:
            device_result["launch_status"] = f"Failed: {err or out}"
            
        time.sleep(2)  # Let it settle
        
        # 4. Run Smoke Test (Monkey runner UI interaction)
        if device_result["launch_status"] == "Success":
            print(f"🐒 [{device_id}] Running UI smoke test (150 random events)...")
            code, out, err = run_cmd([
                ADB_PATH, "-s", device_id, "shell", "monkey",
                "-p", PACKAGE_NAME,
                "--pct-syskeys", "0",  # Don't let monkey press system keys like volume/home
                "-v", "150"
            ])
            if code == 0:
                # Check if still running
                code_ps, out_ps, _ = run_cmd([ADB_PATH, "-s", device_id, "shell", "pidof", PACKAGE_NAME])
                if code_ps == 0 and out_ps.strip():
                    device_result["smoke_test_status"] = "Passed"
                else:
                    device_result["smoke_test_status"] = "Failed (Process terminated during/after test)"
            else:
                device_result["smoke_test_status"] = f"Failed (Monkey exited with code {code})"
                
        # 5. Measure memory usage
        print(f"📊 [{device_id}] Retrieving memory profile...")
        code, out, err = run_cmd([ADB_PATH, "-s", device_id, "shell", "dumpsys", "meminfo", PACKAGE_NAME])
        if code == 0:
            for line in out.splitlines():
                if "TOTAL" in line or "TOTAL:" in line:
                    parts = line.split()
                    for p in parts:
                        try:
                            # Usually the first numeric value in TOTAL line is memory in KB
                            kb = int(p.strip())
                            device_result["memory_usage_mb"] = round(kb / 1024, 2)
                            break
                        except ValueError:
                            continue
                    if device_result["memory_usage_mb"] > 0:
                        break
        
        # Stop logcat
        time.sleep(2)
        logcat_proc.terminate()
        logcat_proc.wait()
        
        # 6. Audit Logcat for crashes/errors
        print(f"🔍 [{device_id}] Auditing logcat for crash traces...")
        if os.path.exists(log_file_path):
            with open(log_file_path, "r", encoding="utf-8", errors="ignore") as f:
                log_lines = f.readlines()
            
            error_keywords = ["FATAL EXCEPTION", "AndroidRuntime", "ANR in", "NullPointerException", "crash", "StackOverflowError"]
            for idx, line in enumerate(log_lines):
                if any(kw.lower() in line.lower() for kw in error_keywords):
                    # Save a window of lines around the error
                    start = max(0, idx - 2)
                    end = min(len(log_lines), idx + 8)
                    crash_snippet = "".join(log_lines[start:end])
                    device_result["crashes_found"].append(crash_snippet)
                if " E " in line or " E/" in line:
                    device_result["errors_count"] += 1
                    
        print(f"✨ [{device_id}] Test suite completed.")
        
    except Exception as ex:
        print(f"❌ [{device_id}] Unexpected error: {ex}")
        device_result["smoke_test_status"] = f"Error: {ex}"
        
    results[device_id] = device_result

def generate_report(results, build_duration):
    """Generates the Markdown test report."""
    report_content = f"""# 📱 Parallel Android Testing Report
Generated on: {time.strftime("%Y-%m-%d %H:%M:%S")}
Build status: **Debug APK Built Successfully** ({build_duration}s)

## 📋 Summary

| Device Model | Device ID | OS Version | Install | Launch | Smoke Test | Launch Time | Memory (RAM) | Logcat Errors |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- |
"""
    
    for device_id, res in results.items():
        launch_t = f"{res['launch_time_ms']} ms" if res['launch_time_ms'] > 0 else "N/A"
        mem = f"{res['memory_usage_mb']} MB" if res['memory_usage_mb'] > 0 else "N/A"
        report_content += f"| {res['model']} | `{res['device_id']}` | {res['os_version']} | {res['install_status']} | {res['launch_status']} | **{res['smoke_test_status']}** | {launch_t} | {mem} | {res['errors_count']} |\n"
        
    report_content += "\n## 🔍 Detailed Device Insights\n"
    
    for device_id, res in results.items():
        report_content += f"### {res['model']} (`{res['device_id']}`)\n"
        report_content += f"- **Launch Performance**: {res['launch_time_ms']} ms\n"
        report_content += f"- **Memory Overhead**: {res['memory_usage_mb']} MB (Heap / Native / Shared)\n"
        
        crashes = res["crashes_found"]
        if crashes:
            report_content += "#### ⚠️ Crashes / Critical Exceptions Found:\n"
            for c in crashes[:5]: # Limit to first 5
                report_content += f"```text\n{c.strip()}\n```\n"
        else:
            report_content += "- **Stability Audit**: No critical crashes or FATAL exceptions found in logcat.\n"
            
        report_content += f"- **Logcat logs**: Saved separately in [device_{device_id}_logcat.log](file:///{os.path.abspath(f'device_{device_id}_logcat.log').replace(os.sep, '/')})\n\n"
        
    report_path = "test_report.md"
    with open(report_path, "w", encoding="utf-8") as f:
        f.write(report_content)
        
    print(f"\n📝 Test report generated successfully: {os.path.abspath(report_path)}")

def main():
    global APK_PATH
    print("=== 🚀 Starting Parallel Android Testing Workflow ===")
    
    # 1. Detect Connected Devices
    devices = get_connected_devices()
    print(f"🔍 Connected ADB devices: {devices}")
    
    if len(devices) < 2:
        print("⚠️ Less than 2 devices connected. Checking for an emulator to use...")
        emulator_id = start_emulator()
        if emulator_id:
            devices = get_connected_devices()
            print(f"🔍 Updated ADB devices: {devices}")
        else:
            print("❌ Failed to start or boot emulator. Continuing tests with currently connected devices...")
            
    if not devices:
        print("❌ No devices or emulators available for testing. Exiting.")
        sys.exit(1)
        
    # 2. Build Debug APK
    print("🛠️ Building Flutter debug APK...")
    start_build = time.time()
    
    # Run flutter build
    build_code, build_out, build_err = run_cmd("flutter build apk --debug", cwd="frontend")
    build_duration = round(time.time() - start_build, 2)
    
    if build_code != 0:
        print(f"❌ Failed to build debug APK: {build_err or build_out}")
        sys.exit(1)
        
    print(f"✅ Debug APK built successfully in {build_duration}s.")
    if not os.path.exists(APK_PATH):
        # Check if APK is at root instead of frontend
        root_apk = os.path.join("build", "app", "outputs", "flutter-apk", "app-debug.apk")
        if os.path.exists(root_apk):
            APK_PATH = root_apk
        else:
            print(f"❌ Built APK not found at target path: {APK_PATH}")
            sys.exit(1)
            
    # 3. Parallel Test Execution
    results = {}
    print(f"🚀 Running parallel tests on: {devices}")
    
    with ThreadPoolExecutor(max_workers=len(devices)) as executor:
        futures = [executor.submit(run_test_on_device, dev_id, results) for dev_id in devices]
        for f in futures:
            f.result() # Wait for all to complete
            
    # 4. Generate Report
    generate_report(results, build_duration)
    print("=== 🎉 Parallel Testing Workflow Finished ===")

if __name__ == "__main__":
    main()
