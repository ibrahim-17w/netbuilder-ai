import io
from types import SimpleNamespace
import unittest
from unittest.mock import patch

import verify_android_release as release


class AndroidReleaseTests(unittest.TestCase):
    def test_real_previous_code_is_required(self):
        source = "name: sample\nversion: 1.3.9+5016\n"
        self.assertEqual(release.release_version(source, "v1.3.9", 5015), ("1.3.9", 5016))
        for tag, previous in (("v1.3.8", 5015), ("v1.3.9", 5016), ("v1.3.9", 4000)):
            with self.subTest(tag=tag, previous=previous), self.assertRaises(ValueError):
                release.release_version(source, tag, previous)

    def test_descriptor_checks_package_signer_version_and_every_abi(self):
        body = b"fixture only"
        candidate = SimpleNamespace(
            open=lambda _: io.BytesIO(body),
            stat=lambda: SimpleNamespace(st_size=len(body)),
        )
        archive = [
            f"lib/{abi}/{library}"
            for abi in release.ABIS
            for library in ("libapp.so", "libflutter.so")
        ]
        signer = "a" * 64
        aapt = "package: name='com.netbuilder.net_builder' versionCode='5016' versionName='1.3.9'\n"
        cert = f"Signer #1 certificate SHA-256 digest: {signer}\n"
        with patch.object(release.zipfile, "ZipFile") as mock_zip:
            mock_zip.return_value.__enter__.return_value.namelist.return_value = archive
            row = release.apk_descriptor(candidate, "1.3.9", 5016, aapt, cert, signer)
            self.assertEqual(row["bytes"], len(body))
            self.assertEqual(row["downloadUrl"], "/installers/NetBuilder-AI-1.3.9-android.apk")
            self.assertEqual(row["artifactPath"], "/installers/NetBuilder-AI-1.3.9+5016-android.apk")
            for badging, output, expected in (
                (aapt.replace("5016", "5015"), cert, signer),
                (aapt + "application-debuggable\n", cert, signer),
                (aapt, cert, "b" * 64),
            ):
                with self.assertRaises(ValueError):
                    release.apk_descriptor(candidate, "1.3.9", 5016, badging, output, expected)
            mock_zip.return_value.__enter__.return_value.namelist.return_value = archive[:-1]
            with self.assertRaisesRegex(ValueError, "x86_64"):
                release.apk_descriptor(candidate, "1.3.9", 5016, aapt, cert, signer)


if __name__ == "__main__":
    unittest.main()
