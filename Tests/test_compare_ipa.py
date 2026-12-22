"""Pruebas del comparador sin certificados, red ni un iPhone."""
import unittest
from contextlib import redirect_stdout
from io import StringIO

from scripts.compare_ipa import compare


class ComparisonTests(unittest.TestCase):
    def compare_to(self, changes, minimum=26):
        manifest = {"CFBundleIdentifier": "dev.leoastray.lavos", "CFBundleVersion": "1"}
        base = (manifest, (2, 26 << 16, 0), set(), set())
        other = ({**manifest, **changes}, (2, minimum << 16, 0), set(), set())
        with redirect_stdout(StringIO()):
            compare(base, other)

    def test_build_and_xcode_metadata_can_change(self):
        self.compare_to({"CFBundleVersion": "4", "DTXcode": "2630"})

    def test_changed_identity_is_rejected(self):
        with self.assertRaises(ValueError):
            self.compare_to({"CFBundleIdentifier": "dev.example.other"})

    def test_new_permission_is_rejected(self):
        with self.assertRaises(ValueError):
            self.compare_to({"NSCameraUsageDescription": "test"})

    def test_changed_minimum_is_rejected(self):
        with self.assertRaises(ValueError):
            self.compare_to({}, minimum=27)

    def test_device_requirements(self):
        self.compare_to({"UIRequiredDeviceCapabilities": ["arm64"]})
        with self.assertRaises(ValueError):
            self.compare_to({"UIRequiredDeviceCapabilities": ["arm64", "gps"]})
