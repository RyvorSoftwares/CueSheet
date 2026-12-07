#!/usr/bin/env python3
"""Generate lightweight, original app icon and legacy launch images."""
import pathlib, struct, zlib, plistlib
root=pathlib.Path("Resources")
def png(name,w,h,icon=False):
    def pixel(x,y):
        if not icon: return (24,30,38)
        X,Y=x/w,y/h
        if .19<X<.81 and .18<Y<.82:
            for row in (.34,.50,.66):
                if abs(Y-row)<.025 and .38<X<.69: return (238,246,246)
                if abs(Y-row)<.032 and .27<X<.33: return (118,220,202)
        return (35,111,121)
    data=b"".join(b"\0"+bytes(v for x in range(w) for v in pixel(x,y)) for y in range(h))
    def chunk(t,d): return struct.pack(">I",len(d))+t+d+struct.pack(">I",zlib.crc32(t+d)&0xffffffff)
    (root/name).write_bytes(b"\x89PNG\r\n\x1a\n"+chunk(b"IHDR",struct.pack(">IIBBBBB",w,h,8,2,0,0,0))+chunk(b"IDAT",zlib.compress(data,9))+chunk(b"IEND",b""))
for name,size in [("Icon-60.png",60),("Icon-60@2x.png",120),("Icon-76.png",76),("Icon-76@2x.png",152)]: png(name,size,size,True)
png("Default-Portrait~ipad.png",768,1024)
png("Default-Landscape~ipad.png",1024,768)
png("Default.png",320,480)
png("Default@2x.png",640,960)
png("Default-568h@2x.png",640,1136)
p=root/"Info.plist"
info=plistlib.loads(p.read_bytes())
info["LSRequiresIPhoneOS"]=True
info["CFBundleIcons"]={"CFBundlePrimaryIcon":{"CFBundleIconFiles":["Icon-60"],"UIPrerenderedIcon":False}}
info["CFBundleIcons~ipad"]={"CFBundlePrimaryIcon":{"CFBundleIconFiles":["Icon-76"],"UIPrerenderedIcon":False}}
p.write_bytes(plistlib.dumps(info))
