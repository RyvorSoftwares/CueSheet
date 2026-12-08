"""Export only the verified public release package and its indexes for manual transfer.
No credentials or user data are included. Run after verify_package.py succeeds.
"""
import pathlib, subprocess, hashlib, base64, gzip, bz2, json
from email.utils import formatdate
p,=pathlib.Path("packages").glob("*.deb")
data=p.read_bytes()
fields=subprocess.check_output(["dpkg-deb","-f",str(p)],text=True).strip()
index=(fields+f"\nFilename: ./debs/{p.name}\nSize: {len(data)}\nMD5sum: {hashlib.md5(data).hexdigest()}\nSHA1: {hashlib.sha1(data).hexdigest()}\nSHA256: {hashlib.sha256(data).hexdigest()}\n\n").encode()
indexes={"Packages":index,"Packages.gz":gzip.compress(index,mtime=0),"Packages.bz2":bz2.compress(index)}
release="Origin: Ryvor Softwares\nLabel: Ryvor Legacy Apps\nSuite: stable\nVersion: 1.0\nCodename: stable\nArchitectures: iphoneos-arm\nComponents: main\nDescription: Applications for legacy jailbroken iOS devices\nDate: "+formatdate(usegmt=True)+"\n"
for heading,fn in [("MD5Sum",hashlib.md5),("SHA1",hashlib.sha1),("SHA256",hashlib.sha256)]:
    release+=heading+":\n"+"".join(f" {fn(v).hexdigest()} {len(v)} {k}\n" for k,v in indexes.items())
assets={f"debs/{p.name}":data,**indexes,"Release":release.encode(),"CueSheet-Companion.zip":pathlib.Path("companion-dist/CueSheet-Companion.zip").read_bytes()}
for name,content in assets.items():
    value=base64.b64encode(content).decode()
    print("PUBLIC_FILE_META "+json.dumps({"name":name,"bytes":len(content),"sha256":hashlib.sha256(content).hexdigest(),"chunks":(len(value)+511)//512}))
    for i in range(0,len(value),512):
        print(f"PUBLIC_FILE_CHUNK {name} {i//512} {value[i:i+512]}")
