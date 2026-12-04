#!/usr/bin/env python3
"""Physical Android regression. Restores Wi-Fi/mobile data even after failure.

Usage: python3 android/Tests/run_offline_cold_start.py DEVICE PRIVATE_CONFIG_JSON
The private config must supply ACCESS_KEY. No credentials are printed or saved
in reports. Only a fresh region claimed by the app can be deleted.
"""
import datetime
import fcntl
import json
import os
from pathlib import Path
import subprocess
import sys
import time


def main():
    device, config = sys.argv[1:3]
    reuse = "--reuse-fixture" in sys.argv[3:]
    keep = "--keep-data-on-failure" in sys.argv[3:]
    cleanup_only = "--cleanup-only" in sys.argv[3:]
    example = Path(__file__).resolve().parents[2]
    report = example / "build/device-test-reports" / (
        "android-cold-start-" + datetime.datetime.now().strftime("%Y%m%d-%H%M%S"))
    report.mkdir(parents=True)
    adb = os.environ.get("ADB_BIN", str(Path.home() / "Library/Android/sdk/platform-tools/adb"))
    flutter = os.environ.get("FLUTTER_BIN", "flutter")
    package = "ai.nextbillion.navigation.nb_navigation_flutter_example"
    activity = package + "/.MainActivity"

    def command(args, check=True, **kwargs):
        return subprocess.run(args, check=check, text=True, capture_output=True, **kwargs)

    def shell(*args, check=True):
        return command([adb, "-s", device, "shell", *args], check=check).stdout.strip()

    wifi = shell("settings", "get", "global", "wifi_on") != "0"
    mobile = shell("settings", "get", "global", "mobile_data") == "1"
    restoration = {"wifi": wifi, "mobileData": mobile}
    (report / "original-network.json").write_text(json.dumps(restoration, indent=2))

    def snapshot():
        result = command([adb, "-s", device, "exec-out", "run-as", package, "cat",
                          "files/offline-cold-start-report.json"], check=False)
        try:
            return json.loads(result.stdout)
        except (ValueError, TypeError):
            return {}

    def phase(name, timeout=1500):
        shell("am", "force-stop", package)
        shell("am", "start", "-W", "-n", activity,
              "--es", "OFFLINE_REGRESSION_PHASE", name)
        current_pid = int(shell("pidof", package).split()[0])
        deadline = time.monotonic() + timeout
        last = ""
        while time.monotonic() < deadline:
            data = snapshot()
            if data.get("currentPid") == current_pid and data.get("currentPhase") == name:
                state = data.get("status", "")
                if state != last:
                    print(f"{name}: {state}", flush=True)
                    last = state
                (report / "report.json").write_text(json.dumps(data, indent=2))
                if state == name.upper() + "_FAILED":
                    # Keep app-only logs before cleanup replaces the process.
                    trace = command([adb, "-s", device, "logcat", "-d", "--pid=" + str(current_pid), "-t", "1500"], check=False)
                    (report / "failure-device.log").write_text(trace.stdout)
                    raise RuntimeError(f"{name} failed; see {report / 'report.json'}")
                if state == name.upper() + "_OK":
                    (report / (name + ".json")).write_text(json.dumps(data, indent=2))
                    return data
            time.sleep(1)
        raise TimeoutError(f"{name} timed out; see {report}")

    installed = False
    permissions = None
    failed = None
    try:
        with (example / ".dart_tool/device-regression.lock").open("w") as lock:
            fcntl.flock(lock, fcntl.LOCK_EX)
            with (report / "build.log").open("w") as log:
                subprocess.run([flutter, "build", "apk", "--profile", "--no-pub",
                                "--target-platform=android-arm64",
                                "--target=integration_test/offline_android_cold_start_app.dart",
                                "--dart-define-from-file=" + str(Path(config).resolve())],
                               cwd=example, stdout=log, stderr=subprocess.STDOUT, check=True)
        command([adb, "-s", device, "install", "-r",
                 str(example / "build/app/outputs/flutter-apk/app-profile.apk")])
        installed = True
        package_state = shell("dumpsys", "package", package)
        permissions = {name: (name + ": granted=true") in package_state for name in [
            "android.permission.ACCESS_FINE_LOCATION", "android.permission.ACCESS_COARSE_LOCATION"]}
        (report / "original-permissions.json").write_text(json.dumps(permissions, indent=2))
        for name in ["android.permission.ACCESS_COARSE_LOCATION", "android.permission.ACCESS_FINE_LOCATION"]:
            if not permissions[name]: shell("pm", "grant", package, name)
        # Preparation uses network; the exact initial connectivity is restored.
        shell("svc", "wifi", "enable")
        if not cleanup_only:
            prepared = snapshot() if reuse else phase("prepare")
            shell("svc", "wifi", "disable")
            shell("svc", "data", "disable")
            offline = phase("offline", timeout=300)
            assert prepared["preparePid"] != offline["offline"]["pid"]
    except BaseException as error:
        failed = error
    finally:
        shell("svc", "wifi", "enable" if wifi else "disable", check=False)
        shell("svc", "data", "enable" if mobile else "disable", check=False)
        if installed and not (keep and failed is not None):
            try:
                phase("cleanup", timeout=180)
            except BaseException as error:
                (report / "cleanup-error.txt").write_text(str(error))
                if failed is None:
                    failed = error
        if permissions is not None:
            for name in ["android.permission.ACCESS_FINE_LOCATION", "android.permission.ACCESS_COARSE_LOCATION"]:
                if not permissions[name]: shell("pm", "revoke", package, name, check=False)
        restored = {"wifi": shell("settings", "get", "global", "wifi_on") != "0",
                    "mobileData": shell("settings", "get", "global", "mobile_data") == "1"}
        (report / "restored-network.json").write_text(json.dumps(restored, indent=2))
        print("Results: " + str(report), flush=True)
    if failed is not None:
        raise failed


if __name__ == "__main__":
    main()
