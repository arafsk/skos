#!/usr/bin/env python3
"""DRAFT. Compress + split the base image and write manifest.json and SHA256SUMS.
Usage: make_manifest.py OUT_DIR IMAGE OVERLAY_TEMPLATE OWNER/REPO TAG ID
Schema: docs/04-BASE-IMAGE-PIPELINE.md
"""
import gzip, hashlib, json, os, shutil, sys

PART = 1900 * 1024 * 1024

def sha256_file(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(4 << 20), b""):
            h.update(chunk)
    return h.hexdigest()

def main():
    out, image, template, repo, tag, image_id = sys.argv[1:7]
    os.makedirs(out, exist_ok=True)
    base_url = f"https://github.com/{repo}/releases/download/{tag}"

    image_sha = sha256_file(image)
    image_size = os.path.getsize(image)

    gz = os.path.join(out, "image.img.gz")
    with open(image, "rb") as src, gzip.open(gz, "wb", compresslevel=6) as dst:
        shutil.copyfileobj(src, dst, 4 << 20)

    parts = []
    with open(gz, "rb") as f:
        idx = 0
        while True:
            chunk = f.read(PART)
            if not chunk:
                break
            name = f"{image_id}.img.gz.part-{chr(97 + idx // 26)}{chr(97 + idx % 26)}"
            path = os.path.join(out, name)
            with open(path, "wb") as p:
                p.write(chunk)
            parts.append({"url": f"{base_url}/{name}", "sha256": sha256_file(path), "size": len(chunk)})
            idx += 1
    os.remove(gz)

    t_name = "overlay-template.img.gz"
    t_path = os.path.join(out, t_name)
    with open(template, "rb") as src, gzip.open(t_path, "wb") as dst:
        shutil.copyfileobj(src, dst)

    manifest = {
        "id": image_id, "distro": "ubuntu", "version": "24.04", "arch": "arm64",
        "compression": "gzip", "parts": parts,
        "imageSha256": image_sha, "imageSize": image_size,
        "overlayDevice": "/dev/vdb",
        "overlayTemplate": {"url": f"{base_url}/{t_name}", "sha256": sha256_file(t_path), "size": os.path.getsize(t_path)},
    }
    with open(os.path.join(out, "manifest.json"), "w") as f:
        json.dump(manifest, f, indent=2)

    with open(os.path.join(out, "SHA256SUMS"), "w") as f:
        for name in sorted(os.listdir(out)):
            if name != "SHA256SUMS":
                f.write(f"{sha256_file(os.path.join(out, name))}  {name}\n")

if __name__ == "__main__":
    main()
