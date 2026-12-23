"""Synchronize actual Android activity transitions before interacting with their UI."""
import re
import time
from device import PACKAGE, adb


def foreground_package():
    for line in adb('shell', 'dumpsys', 'activity', 'activities').splitlines():
        if 'topResumedActivity' in line or 'mResumedActivity' in line:
            match = re.search(r'\b([A-Za-z][A-Za-z0-9_.]+)/[A-Za-z0-9_.$]+', line)
            if match:
                return match.group(1)
    return None


def wait_foreground(expected, seconds=20):
    deadline = time.monotonic() + seconds
    while time.monotonic() < deadline:
        if foreground_package() == expected:
            return
        time.sleep(0.2)
    raise AssertionError('Android did not resume ' + expected)


def launch():
    adb('shell', 'am', 'start', '-W', '-n', PACKAGE + '/.MainActivity')
    wait_foreground(PACKAGE)


def home_and_resume():
    adb('shell', 'input', 'keyevent', 'KEYCODE_HOME')
    deadline = time.monotonic() + 20
    while time.monotonic() < deadline:
        foreground = foreground_package()
        if foreground and foreground != PACKAGE:
            launch()
            return
        time.sleep(0.2)
    raise AssertionError('Android did not complete the Home transition')


def restart():
    adb('shell', 'am', 'force-stop', PACKAGE)
    launch()
