"""Tests for stripping multi-MB embedded payloads from harvested device blocks."""
from __future__ import annotations

import xml.etree.ElementTree as ET

import pkt_template_build as tb


def test_clean_device_strips_large_http_file_blobs():
    big_b64 = "A" * (tb._MAX_FILE_TEXT_BYTES + 1024)
    block = (
        "<DEVICE>"
        "<ENGINE>"
        "<NAME translate=\"true\">Server0</NAME>"
        "<TYPE model=\"Server-PT\">Server</TYPE>"
        "<HTTP_SERVER><ENABLED>1</ENABLED>"
        "<FILE class=\"CFileSystem\">"
        "<NAME>http:</NAME>"
        "<FILE_CONTENT class=\"CHttpPage\">"
        "<TEXT>&lt;img src=\"IMG_8918.JPG\"&gt;</TEXT>"
        "</FILE_CONTENT>"
        "<FILES>"
        "<FILE class=\"CFile\"><NAME>IMG_8918.JPG</NAME>"
        f"<FILE_CONTENT class=\"CHttpPage\"><TEXT>{big_b64}</TEXT></FILE_CONTENT>"
        "</FILE>"
        "<FILE class=\"CFile\"><NAME>index.html</NAME>"
        "<FILE_CONTENT class=\"CHttpPage\"><TEXT>Hello</TEXT></FILE_CONTENT>"
        "</FILE>"
        "</FILES>"
        "</FILE>"
        "</HTTP_SERVER>"
        "</ENGINE>"
        "</DEVICE>"
    ).encode("utf-8")

    cleaned = tb.clean_device(block)
    assert len(cleaned) < 2000
    root = ET.fromstring(cleaned)
    names = [el.text for el in root.findall(".//FILES/FILE/NAME")]
    assert "IMG_8918.JPG" not in names
    assert "index.html" in names
    http_fs = root.find(".//HTTP_SERVER/FILE")
    assert http_fs is not None and http_fs.findtext("NAME") == "http:"
    assert "IMG_8918.JPG" not in (http_fs.findtext("FILE_CONTENT/TEXT") or "")
