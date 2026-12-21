"""Exercise the launcher's JSON input and destination output without Xcode."""
import json
from pathlib import Path
import subprocess
import sys
import unittest

SELECTOR = Path(__file__).with_name("select_simulator.py")
IOS = "com.apple.CoreSimulator.SimRuntime.iOS-"


def phone(udid, state="Shutdown", name="iPhone 18 Pro", available=True):
    return dict(name=name, udid=udid, state=state, isAvailable=available)


class SimulatorSelectionTests(unittest.TestCase):
    def select(self, devices, runtimes=()):
        return subprocess.run(
            [sys.executable, str(SELECTOR)], text=True, capture_output=True,
            input=json.dumps(dict(devices=devices, runtimes=runtimes)),
        )

    def test_hardware_suffix_does_not_hide_booted_phone(self):
        result = self.select({
            IOS + "27-3-iPhone19-1": [phone("new")],
            IOS + "27-2": [phone("running", "Booted")],
        })
        self.assertEqual(result.stdout, "running\n", result.stderr)
        self.assertIn("iOS 27.2 (booted)", result.stderr)

    def test_hardware_specific_runtime_is_itself_selectable(self):
        result = self.select({IOS + "27-3-1-iPhone19-2": [phone("available")]})
        self.assertEqual(result.stdout, "available\n", result.stderr)
        self.assertIn("iOS 27.3.1", result.stderr)
        self.assertNotIn("iPhone19", result.stderr)

    def test_xcode_version_takes_precedence_and_sorts_numerically(self):
        key = IOS + "iPhone19-2"
        result = self.select({
            key: [phone("newest", name="iPhone 18")],
            IOS + "27-9": [phone("older")],
        }, [dict(identifier=key, version="27.10")])
        self.assertEqual(result.stdout, "newest\n", result.stderr)

    def test_unusable_entries_are_skipped(self):
        result = self.select({
            IOS + "unknown": [phone("unknown", "Booted")],
            IOS + "16-4": [phone("old", "Booted")],
            IOS + "27-3": [phone("unavailable", "Booted")],
            IOS + "27-2": [phone("offline", available=False), phone("tablet", name="iPad Pro")],
            IOS + "17-0": [phone("base", name="iPhone 15"), phone("preferred")],
        }, [dict(identifier=IOS + "27-3", version="27.3", isAvailable=False)])
        self.assertEqual(result.stdout, "preferred\n", result.stderr)

    def test_no_match_stops_before_build_without_traceback(self):
        result = self.select({IOS + "iPhone19-2": [phone("unknown")]})
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(result.stdout, "")
        self.assertIn("iOS 17", result.stderr)
        self.assertNotIn("Traceback", result.stderr)


if __name__ == "__main__":
    unittest.main()
