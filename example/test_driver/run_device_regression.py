#!/usr/bin/env python3
"""Build first, then drive the exact target. Never accept a previous app run.

Example:
  FLUTTER_BIN=/path/to/flutter python3 test_driver/run_device_regression.py \
    --platform ios --device DEVICE --config PRIVATE_JSON \
    --target integration_test/offline_bridge_test.dart \
    --expected 'new truck options survive a real route request'
"""
import argparse
import datetime
import fcntl
import json
import os
from pathlib import Path
import subprocess


def validate_result(text, expected, returncode):
    build_errors = ["Failed to build iOS app", "Could not build the precompiled application",
                    "** BUILD FAILED **", "BUILD FAILED in", "Gradle task assemble"]
    if returncode or any(marker in text for marker in build_errors):
        raise RuntimeError("Build or test failed; any old-app output is invalid")
    if expected not in text or "All tests passed" not in text:
        raise RuntimeError("Expected test identity and success marker were not both observed")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--platform", choices=["ios", "android"], required=True)
    parser.add_argument("--device", required=True)
    parser.add_argument("--config", required=True)
    parser.add_argument("--target", required=True)
    parser.add_argument("--expected", required=True)
    parser.add_argument("--mode", choices=["debug", "profile"], default="debug")
    parser.add_argument("--define", action="append", default=[])
    args = parser.parse_args()
    example = Path(__file__).resolve().parents[1]
    report = example / "build/device-test-reports" / (
        args.platform + "-" + Path(args.target).stem + "-" +
        datetime.datetime.now().strftime("%Y%m%d-%H%M%S"))
    report.mkdir(parents=True)
    flutter = os.environ.get("FLUTTER_BIN", "flutter")
    common = ["--" + args.mode, "--no-pub", "--target=" + args.target,
              "--dart-define-from-file=" + str(Path(args.config).resolve())]
    common += ["--dart-define=" + value for value in args.define]
    # Flutter targets share generated files. Serialize builds and drives even
    # when callers start one runner for each connected device.
    with (example / ".dart_tool/device-regression.lock").open("w") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        build = [flutter, "build", "ios" if args.platform == "ios" else "apk", *common]
        if args.platform == "android":
            build.append("--target-platform=android-arm64")
        with (report / "build.log").open("w") as output:
            subprocess.run(build, cwd=example, stdout=output, stderr=subprocess.STDOUT, check=True)
        with (report / "device.log").open("w") as output:
            binary = (example / "build/ios/iphoneos/Runner.app" if args.platform == "ios" else
                      example / ("build/app/outputs/flutter-apk/app-" + args.mode + ".apk"))
            run = subprocess.run([flutter, "drive", "--use-application-binary=" + str(binary), *common,
                                  "--driver=test_driver/integration_test.dart", "-d", args.device],
                                 cwd=example, stdout=output, stderr=subprocess.STDOUT,
                                 env={**os.environ, "FLUTTER_TEST_OUTPUTS_DIR": str(report)})
        # A launch failure must never pick up another device's last response.
        response = report / "integration_response_data.json"
        if response.exists():
            response.rename(report / "report.json")
        text = (report / "device.log").read_text(errors="replace")
        validate_result(text, args.expected, run.returncode)
        (report / "result.json").write_text(json.dumps({"passed": True,
            "platform": args.platform, "target": args.target, "expected": args.expected,
            "mode": args.mode}, indent=2))
    print("Results: " + str(report), flush=True)


if __name__ == "__main__":
    main()
