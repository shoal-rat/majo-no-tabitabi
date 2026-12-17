"""Correct the type of the optional Vulkan feature values in Godot's non-Gradle export.

Android ResXMLTree offsets are relative to the start of the attribute extension.
Keep the string pool, raw text and all other attributes byte-for-byte identical.
Run only on the unsigned export, before alignment and signing.
"""
from pathlib import Path
from struct import pack_into, unpack_from
import sys
import zipfile

ANDROID = "http://schemas.android.com/apk/res/android"
VULKAN = {"android.hardware.vulkan.level", "android.hardware.vulkan.version"}
STRING, INT, HEX, BOOLEAN = 3, 16, 17, 18


def normalize(xml):
    data = bytearray(xml)
    kind, pos, total = unpack_from("<HHI", data)
    if kind != 3 or pos != 8 or total != len(data):
        raise ValueError("Expected compiled AndroidManifest.xml")

    def word(index):
        if index >= count:
            raise ValueError("Bad manifest string index")
        offset = pool + unpack_from("<I", data, indices + 4 * index)[0]
        if utf8:
            offset += 2 if data[offset] & 128 else 1  # UTF-16 length
            size = data[offset]
            offset += 1
            if size & 128:
                size = ((size & 127) << 8) | data[offset]
                offset += 1
            return data[offset:offset + size].decode("utf-8")
        size, = unpack_from("<H", data, offset)
        offset += 2
        if size & 32768:
            size = ((size & 32767) << 16) | unpack_from("<H", data, offset)[0]
            offset += 2
        return data[offset:offset + size * 2].decode("utf-16-le")

    count = 0
    while pos < total:
        kind, header, length = unpack_from("<HHI", data, pos)
        if header < 8 or length < header or pos + length > total:
            raise ValueError("Bad Android XML chunk")
        ext = pos + header
        end = pos + length
        if kind == 1:  # RES_STRING_POOL_TYPE
            count, _, flags, start = unpack_from("<4I", data, pos + 8)
            indices, pool, utf8 = ext, pos + start, flags & 256
        elif kind == 0x102 and word(unpack_from("<I", data, ext + 4)[0]) == "uses-feature":
            start, stride, number = unpack_from("<HHH", data, ext + 8)
            if start < 20 or stride < 20 or ext + start + stride * number > end:
                raise ValueError("Bad uses-feature attributes")
            attrs = {}
            for i in range(number):
                at = ext + start + i * stride
                ns, name, _, size, _, tag, value = unpack_from("<IIIHBBI", data, at)
                if ns != 0xffffffff and word(ns) == ANDROID and size == 8 and tag == STRING:
                    attrs[word(name)] = (at, word(value))
            if attrs.get("name", (0, ""))[1] in VULKAN:
                if attrs.get("required", (0, ""))[1] == "false":
                    pack_into("<BI", data, attrs["required"][0] + 15, BOOLEAN, 0)
                if "version" in attrs:
                    at, raw = attrs["version"]
                    pack_into("<BI", data, at + 15, HEX if raw.lower().startswith("0x") else INT, int(raw, 0))
        pos = end
    return bytes(data)


if __name__ == "__main__":
    with zipfile.ZipFile(sys.argv[1]) as package:
        source = package.read("AndroidManifest.xml")
    result = normalize(source)
    if result != source:
        Path(sys.argv[2]).write_bytes(result)
