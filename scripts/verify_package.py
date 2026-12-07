#!/usr/bin/env python3
import pathlib, subprocess, tempfile, struct, plistlib
packages=list(pathlib.Path("packages").glob("*.deb"))
assert len(packages)==1, f"Expected exactly one package, got {packages}"
package=packages[0]
def run(*args): return subprocess.check_output(args,text=True).strip()
assert run("dpkg-deb","-f",str(package),"Package")=="uk.co.ryvor.cuesheet"
assert run("dpkg-deb","-f",str(package),"Architecture")=="iphoneos-arm"
with tempfile.TemporaryDirectory() as tmp:
    subprocess.check_call(["dpkg-deb","-x",str(package),tmp])
    app=pathlib.Path(tmp)/"Applications/CueSheet.app"
    info=plistlib.loads((app/"Info.plist").read_bytes())
    assert info["MinimumOSVersion"]=="9.0"
    assert info["CFBundleExecutable"]=="CueSheet"
    executable=(app/"CueSheet").read_bytes()
    magic,cpu,subtype,filetype,ncmds,sizeofcmds,flags=struct.unpack_from("<7I",executable)
    assert magic==0xfeedface and cpu==12 and subtype&0xffffff==9 and filetype==2, "Expected ARMv7 Mach-O executable"
    pos=28; signed=False
    for i in range(ncmds):
        cmd,size=struct.unpack_from("<II",executable,pos)
        assert size>=8
        if cmd==0x1d:
            offset,length=struct.unpack_from("<II",executable,pos+8)
            signed=length>0 and offset+length<=len(executable)
        pos+=size
    assert signed,"Missing code signature"
    assert (app/"Icon-76.png").is_file()
print("Verified ARMv7 Mach-O, signature, iOS 9 metadata and package layout:",package)
