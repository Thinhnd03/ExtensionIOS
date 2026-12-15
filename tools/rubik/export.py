"""Writes the website's Rubik 3×3 methods (data and texts, D:\\Tool\\VideoToolkitWebsite) as the app's JSON files
(Extension/Features/Rubik/Cube3/Methods/): bundles export.ts with the website's esbuild, then runs it with Node.

    python tools/rubik/export.py
"""
import os
import shutil
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
WEB = os.path.normpath(os.path.join(HERE, "..", "..", "..", "VideoToolkitWebsite"))
OUT = os.path.normpath(os.path.join(HERE, "..", "..", "Extension", "Features", "Rubik", "Cube3", "Methods"))
BUNDLE = os.path.join(HERE, "export.bundle.cjs")

esbuild = os.path.join(WEB, "node_modules", ".bin", "esbuild.cmd" if os.name == "nt" else "esbuild")
subprocess.run([esbuild, os.path.join(HERE, "export.ts"), "--bundle", "--platform=node", "--format=cjs",
                f"--alias:@web={os.path.join(WEB, 'src', 'app')}", f"--outfile={BUNDLE}", "--log-level=warning"],
               check=True)
try:
    if os.path.isdir(OUT):
        shutil.rmtree(OUT)
    subprocess.run(["node", BUNDLE, OUT], check=True)
finally:
    os.remove(BUNDLE)
sys.exit(0)
