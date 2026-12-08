from pathlib import Path
from zipfile import ZipFile, ZIP_DEFLATED
out=Path("companion-dist");out.mkdir(exist_ok=True)
with ZipFile(out/"CueSheet-Companion.zip","w",compression=ZIP_DEFLATED) as z:
    for name in ("companion.py","index.html","README.md","Start-Windows.cmd","Start-Mac.command","Start-Linux.sh"):
        z.write(Path("companion")/name,arcname=name)
